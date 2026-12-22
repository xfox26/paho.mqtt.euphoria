# eu-mqtt — Threading & Concurrency Guide

## API Modes at a Glance

| Mode | Layer / Entry | Paho Background Thread | Receive Mechanism |
| :--- | :--- | :--- | :--- |
| **Threaded / Channel-Based** | Layer 1 (`mqtt_threaded.e` / `mqtt.e`) | Yes (auto-attached by Threaded Euphoria) | `mqtt_recv(c, timeout_ms)` or `chan_select()` on `mqtt_msg_chan(c)` / `mqtt_event_chan(c)` |
| **Synchronous Polling** | Layer 2a (`paho_mqtt.e`, no `setCallbacks*`) | No (single-threaded) | `MQTTClient_receive(hndl, timeout_sec)` and `MQTTClient_yield()` |
| **Raw Async Callbacks** | Layer 2b (`paho_mqtt.e`, `setCallbacks*`) | Yes (auto-attached by Threaded Euphoria) | User `on_message` / `on_delivery` / `on_lost` callbacks via `chan_send()` / `shared_*` / `mutex_*` |

## Thread-Safety Contract

- **Safe across OS threads:**
  - `MQTTClient_global_init()` is protected by a process-global mutex + `shared_*` flag and runs exactly once.
  - `mqtt_msg_chan(c)` and `mqtt_event_chan(c)` are `std/thread.e` channels safe to pass into `chan_select()` alongside timers, other brokers, or `eu-lvgl` UI channels.
  - `MQTTClient_setCallbacks()` / `MQTTClient_setCallbacksWithContext()` store callback routing metadata in a C-heap struct rather than mutable Euphoria globals, so Paho's auto-attached foreign thread never reads stale global snapshots.
- **Inside foreign-thread callbacks (Layer 2 `MQTTClient_setCallbacks*`):**
  - Paho invokes `messageArrived`, `deliveryComplete`, and `connectionLost` from its internal background C thread (`pthread` / Win32 thread).
  - User callbacks MUST communicate state **only** via `chan_send()`, `chan_try_send()`, `thread_send()`, `shared_*`, or `mutex_*`. Never read or mutate ordinary module globals.
  - `rid_messageArrived` MUST be `>= 0` when installing callbacks (Paho C returns `MQTTCLIENT_FAILURE` otherwise).
- **Do NOT mix sync receive and async callbacks in the same process:**
  - Eclipse Paho C runs a **process-global** background thread once any client connects with `MQTTClient_setCallbacks*()` (including `mqtt_open()`). After that, `MQTTClient_receive()` returns `-1` for all clients in the process.
- **Safe shutdown (`mqtt_close()` — `[RISK-020]`):**
  1. Set the `shared_*` closing flag so in-flight callbacks return immediately.
  2. Call `chan_close()` on `msg_chan` and `event_chan` to unblock any waiting `chan_send()`.
  3. Call `MQTTClient_disconnect()` and `MQTTClient_destroy()` so Paho's internal thread terminates for the handle.
  4. Drain and destroy owned channels, the shared flag, and the C-heap context block.

## Recommended Pattern with `chan_select()`

```euphoria
include std/thread.e
include ext/mqtt/mqtt.e

object a = mqtt_open("tcp://127.0.0.1:1883", "client_a")
object b = mqtt_open("tcp://127.0.0.1:1883", "client_b")
{} = mqtt_sub(a, "sensors/#", 1)
{} = mqtt_sub(b, "alerts/#", 1)

sequence sel = chan_select({
    {SELECT_RECV, mqtt_msg_chan(a)},
    {SELECT_RECV, mqtt_msg_chan(b)}
}, 5)
if sel[1] = SELECT_RECV then
    printf(1, "[case %d] %s: %s\n", {sel[2], sel[3][RE_TOPICNAME], sel[3][RE_MESSAGE]})
end if

mqtt_close(a)
mqtt_close(b)
```

## Platform Notes

- **Linux** (`linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm`): ships self-contained `lib/libpaho-mqtt3cs.so` (static OpenSSL 3.5.0) + `lib/cacert.pem`.
- **Windows** (`windows-x64`, `windows-x86`): ships self-contained `lib/paho-mqtt3cs.dll` (static OpenSSL 3.5.0, `-static-libgcc`, zero `libgcc`/`libwinpthread` dependencies) + `lib/cacert.pem`. On Windows 32-bit, `loader.e`'s `c_sym()` and `make_callback()` automatically apply the required `'+'` `cdecl` prefix (`[EINS-002]` / `[RISK-021]`).
- **TLS hostname verification:** Paho C 1.3.x uses OpenSSL `X509_check_host()` when `SO_VERIFY = 1` / `"verify_host", 1`, so match DNS hostnames/SANs (e.g. `ssl://localhost:8883`) rather than raw IP literals.
