# paho.mqtt.euphoria

Synchronous [Eclipse Paho MQTT C](https://github.com/eclipse-paho/paho.mqtt.c) (`paho-mqtt3c`) wrapper for **OpenEuphoria 4.1+** (32-bit and 64-bit, Windows and Linux).

## Requirements

- **OpenEuphoria 4.1+** (`eui` / `euc`)
- **Eclipse Paho MQTT C Client Library (`paho-mqtt3c` 1.3.x)**:
  - **Windows (32-bit):** `paho-mqtt3c.dll` (v1.3.0, Win32) is included in this repository.
  - **Windows (64-bit):** replace `paho-mqtt3c.dll` with a 64-bit build of `paho-mqtt3c.dll`.
  - **Linux (32-bit / 64-bit):** install the shared library so `libpaho-mqtt3c.so` or `libpaho-mqtt3c.so.1` is available on the system library path (for example, `sudo apt install libpaho-mqtt1.3` on Debian/Ubuntu).

## Why Only Synchronous Functions Are Supported (No Async Callbacks)

Eclipse Paho's `paho-mqtt3c` library can run in two modes:

1. **Single-threaded synchronous mode** (default, when `MQTTClient_setCallbacks` is **not** called): Paho creates no background threads; all network I/O, keep-alive pings, and QoS handshakes happen on the calling thread during `MQTTClient_receive()`, `MQTTClient_waitForCompletion()`, `MQTTClient_publish()`, or `MQTTClient_yield()`.
2. **Multi-threaded callback mode** (when `MQTTClient_setCallbacks` **is** called): Paho spawns a native background OS thread (`pthread` / Win32 thread) that directly invokes the registered `messageArrived`, `deliveryComplete`, and `connectionLost` callbacks from that background thread.

**Why async callbacks were removed from this wrapper:**

- The **OpenEuphoria interpreter and C runtime are not thread-safe** for concurrent re-entry from external OS threads. Sequence reference counting, memory allocation, call stacks, global variables, and I/O buffers have no internal locking (no mutex/GIL).
- Calling an OpenEuphoria `call_back()` from Paho's background thread while the main thread executes Euphoria code causes race conditions, silent memory corruption, and random crashes.
- Because `paho-mqtt3c` is natively designed to work cleanly in single-threaded mode, restricting this wrapper to the synchronous API guarantees **100% thread-safe execution** without requiring an extra compiled C bridge/queue binary.

> **Note on `MQTTClient_setTraceCallback`:** Because no background thread is created in synchronous mode, Paho only emits trace callbacks on the calling thread during `MQTTClient_*` calls, making `MQTTClient_setTraceCallback` safe to use.

### Achieving Safe Concurrency in OpenEuphoria

If your application needs to publish, subscribe, and handle UI/console events concurrently without blocking, use either:

- **Short-timeout polling loops:** call `MQTTClient_receive(client, 0.05)` (50 ms) or `MQTTClient_yield()` inside your main loop (see [sync_multiple_subscriber.ex](sync_multiple_subscriber.ex) and [sync_reconnect_persistence.ex](sync_reconnect_persistence.ex)).
- **OpenEuphoria Cooperative Multitasking (`task_create` / `task_schedule` / `task_yield`):** all cooperative tasks share the single main OS thread, so sharing sequences, client handles, and I/O is completely thread-safe (see [sync_cooperative_tasks.ex](sync_cooperative_tasks.ex)).

## Quick Start

### Publishing a Message

```euphoria
include paho-mqtt3c.e

MQTTClient_global_init()

atom client = MQTTClient_create("tcp://127.0.0.1:1883", "pub_example", MQTTCLIENT_PERSISTENCE_NONE)
if client <= 0 then
    puts(2, "Create failed: " & MQTTClient_strerror(client) & "\n")
    abort(1)
end if

sequence options = default_connectOptions
options[CO_USERNAME] = "my_user"
options[CO_PASSWORD] = "my_pass"

atom ret = MQTTClient_connect(client, options)
if ret != MQTTCLIENT_SUCCESS then
    puts(2, "Connect failed: " & MQTTClient_strerror(ret) & "\n")
    MQTTClient_destroy(client)
    abort(1)
end if

atom token = MQTTClient_publish(client, "sensors/temp", "24.2", 1, 0)
if token < 0 then
    puts(2, "Publish failed: " & MQTTClient_strerror(token) & "\n")
elsif token > 0 then
    MQTTClient_waitForCompletion(client, token, 10)
end if

MQTTClient_disconnect(client, 10)
MQTTClient_destroy(client)
```

### Subscribing and Receiving Messages

```euphoria
include paho-mqtt3c.e

MQTTClient_global_init()

atom client = MQTTClient_create("tcp://127.0.0.1:1883", "sub_example", MQTTCLIENT_PERSISTENCE_NONE)
sequence options = default_connectOptions

if MQTTClient_connect(client, options) = MQTTCLIENT_SUCCESS then
    MQTTClient_subscribe(client, "sensors/#", 1)

    object msg = MQTTClient_receive(client, 5) -- wait up to 5 seconds
    if sequence(msg) then
        printf(1, "Received [%s]: %s\n", {msg[RE_TOPICNAME], msg[RE_MESSAGE]})
    elsif msg = MQTTCLIENT_RECEIVE_TIMEOUT then
        puts(1, "Timed out waiting for message\n")
    else
        puts(2, "Error: " & MQTTClient_strerror(msg) & "\n")
    end if

    MQTTClient_unsubscribe(client, "sensors/#")
    MQTTClient_disconnect(client, 10)
end if

MQTTClient_destroy(client)
```

## API Overview

All timeout parameters in this wrapper are specified in **seconds** (fractional values such as `0.05` for 50 ms are supported) and are converted to milliseconds internally for Paho C.

### Client Lifecycle & Connection
- `MQTTClient_global_init(atom do_open_ssl = 0)` — Global library initialization (call once at startup).
- `MQTTClient_create(sequence server_uri, sequence client_id, atom persistence_type = MQTTCLIENT_PERSISTENCE_NONE, object persistence_context = NULL)` — Creates a client handle. Returns a positive handle on success or a negative error code on failure. When using `MQTTCLIENT_PERSISTENCE_DEFAULT`, `persistence_context` may be a directory path string (e.g. `"./mqtt_persistence"`) or `NULL` for the current working directory.
- `MQTTClient_connect(atom hndl, sequence options = default_connectOptions)` — Connects to the broker. Supports `CO_USERNAME`, `CO_PASSWORD` (independent; `""` or `NULL` omits the field), `CO_WILL` (`default_willOptions`), `CO_SERVERURIS` (sequence of failover URIs), `CO_CLEANSESSION`, `CO_KEEPALIVEINTERVAL`, `CO_MQTTVERSION`, etc.
- `MQTTClient_isConnected(atom hndl)` — Returns `1` if connected, `0` otherwise.
- `MQTTClient_disconnect(atom hndl, atom timeout)` — Gracefully disconnects (waiting up to `timeout` seconds for in-flight work).
- `MQTTClient_destroy(atom hndl)` — Frees the client handle.

### Publishing & Subscribing
- `MQTTClient_publish(atom hndl, sequence topicName, sequence payload, atom qos, atom retained)` — Publishes text or binary payloads (empty `""` clears retained messages). Returns `0` for QoS 0 success, a positive delivery token for QoS 1/2, or a negative error code.
- `MQTTClient_waitForCompletion(atom hndl, atom token, atom timeout)` — Blocks up to `timeout` seconds until delivery of `token` completes.
- `MQTTClient_getPendingDeliveryTokens(atom hndl)` — Returns a sequence of pending delivery token integers, or a negative error code.
- `MQTTClient_subscribe(atom hndl, sequence topic, atom qos)` — Subscribes to a single topic filter.
- `MQTTClient_subscribeMany(atom hndl, sequence topics)` — Subscribes to a list of `{topic, qos}` pairs.
- `MQTTClient_unsubscribe(atom hndl, sequence topic)` — Unsubscribes from a single topic filter.
- `MQTTClient_unsubscribeMany(atom hndl, sequence topics)` — Unsubscribes from a sequence of topic strings.
- `MQTTClient_receive(atom hndl, atom timeout)` — Waits up to `timeout` seconds for the next message (also servicing keep-alive pings). Returns:
  - A sequence `{topicName, message, qos, retained, dup, msgid}` indexed by `RE_TOPICNAME`, `RE_MESSAGE`, `RE_QOS`, `RE_RETAINED`, `RE_DUP`, `RE_MSGID`;
  - `MQTTCLIENT_RECEIVE_TIMEOUT` (`1`) on timeout;
  - A negative error code (e.g. `MQTTCLIENT_DISCONNECTED`) on failure.
- `MQTTClient_yield()` — Services keep-alive pings and protocol acknowledgements when not calling `MQTTClient_receive()`.

### Diagnostics & Utilities
- `MQTTClient_getVersionInfo()` — Returns a sequence of `{name, value}` string pairs describing the loaded Paho library.
- `MQTTClient_strerror(atom code)` — Returns a human-readable error message for an MQTT return code.
- `MQTTClient_setTraceLevel(integer level)` — Sets trace verbosity (`MQTTCLIENT_TRACE_MAXIMUM` .. `MQTTCLIENT_TRACE_FATAL`).
- `MQTTClient_setTraceCallback(integer rid_trace)` — Registers a `procedure(atom level, sequence message)` via `routine_id()`, or pass `-1` to disable tracing.
- `MQTTClient_free(atom pointer)` / `MQTTClient_freeMessage(atom ptr_msg)` — Low-level Paho heap deallocation wrappers.

## Examples

| File | Scenario Demonstrated |
| :--- | :--- |
| [show_version.ex](show_version.ex) | Prints all version metadata from `MQTTClient_getVersionInfo()`. |
| [sync_publisher.ex](sync_publisher.ex) | Publishes with QoS 0, QoS 2 (`waitForCompletion`), and retained messages. |
| [sync_subscriber.ex](sync_subscriber.ex) | Basic single-topic subscriber loop using `MQTTClient_receive()`. |
| [sync_subscribemany.ex](sync_subscribemany.ex) | Multi-topic subscription and MQTT wildcards (`+` and `#`) with `subscribeMany` / `unsubscribeMany`. |
| [sync_multiple_publisher.ex](sync_multiple_publisher.ex) | Publishing to multiple brokers/clients simultaneously. |
| [sync_multiple_subscriber.ex](sync_multiple_subscriber.ex) | Subscribing to multiple brokers in a single-threaded polling loop. |
| [sync_subscriber_lastwill.ex](sync_subscriber_lastwill.ex) | IoT presence pattern using Last Will and Testament (LWT) and retained `"online"`/`"offline"` status. |
| [sync_reconnect_persistence.ex](sync_reconnect_persistence.ex) | Resilient client with disk persistence (`persistence_context` directory), persistent session (`cleansession = 0`), failover URIs, automatic reconnect, `yield`, and pending delivery tokens. |
| [sync_cooperative_tasks.ex](sync_cooperative_tasks.ex) | Thread-safe concurrent publisher + subscriber using OpenEuphoria cooperative multitasking (`task_create` / `task_schedule` / `task_yield`). |
| [trace_subscriber.ex](trace_subscriber.ex) | Protocol debugging using `MQTTClient_setTraceLevel()` and `MQTTClient_setTraceCallback()`. |
