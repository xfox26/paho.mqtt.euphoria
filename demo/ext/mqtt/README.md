# paho.mqtt.euphoria Demos

Runnable examples organized from simple Layer 1 channel-based usage to full Layer 2 Eclipse Paho MQTT C control. Run from the repository root (uses `eu.cfg` with `-i include`).

## Threaded / Async / TLS Demos (Layer 1 & 2)

| File | Scenario |
| :--- | :--- |
| [threaded_multi_broker_select.ex](threaded_multi_broker_select.ex) | Multiplexing multiple MQTT connections with `chan_select()` using Layer 1 `ext/mqtt/mqtt.e` (no polling). |
| [async_callbacks_chan.ex](async_callbacks_chan.ex) | Raw Layer 2 `MQTTClient_setCallbacksWithContext()` forwarding messages and events from Paho's C thread into `std/thread.e` channels. |
| [tls_subscriber.ex](tls_subscriber.ex) | Secure `ssl://` subscriber using `paho-mqtt3cs` with explicit CA or automatic `lib/cacert.pem` fallback. |

## Synchronous & Diagnostic Demos (Layer 2)

| File | Scenario |
| :--- | :--- |
| [show_version.ex](show_version.ex) | Prints version and OpenSSL metadata from `MQTTClient_getVersionInfo()`. |
| [sync_publisher.ex](sync_publisher.ex) | Publishes QoS 0, QoS 2 (`waitForCompletion`), and retained messages. |
| [sync_subscriber.ex](sync_subscriber.ex) | Single-topic subscriber loop using `MQTTClient_receive()`. |
| [sync_subscribemany.ex](sync_subscribemany.ex) | Multi-topic subscriptions and wildcards (`+`, `#`) via `subscribeMany` / `unsubscribeMany`. |
| [sync_multiple_publisher.ex](sync_multiple_publisher.ex) | Publishing across multiple clients/brokers. |
| [sync_multiple_subscriber.ex](sync_multiple_subscriber.ex) | Polling multiple brokers in single-threaded mode. |
| [sync_subscriber_lastwill.ex](sync_subscriber_lastwill.ex) | IoT presence using Last Will and Testament (LWT). |
| [sync_reconnect_persistence.ex](sync_reconnect_persistence.ex) | Disk persistence, persistent session (`cleansession = 0`), failover URIs, reconnect, and `yield`. |
| [sync_cooperative_tasks.ex](sync_cooperative_tasks.ex) | Cooperative multitasking (`task_create` / `task_schedule` / `task_yield`). |
| [trace_subscriber.ex](trace_subscriber.ex) | Protocol trace debugging with `MQTTClient_setTraceLevel()` and `MQTTClient_setTraceCallback()`. |

> **Note:** Do not mix synchronous `MQTTClient_receive()` with active `MQTTClient_setCallbacks*()` / `mqtt_open()` clients in the same OS process — Paho C starts a process-global background thread when callbacks are active.
