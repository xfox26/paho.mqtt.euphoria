# eu-mqtt (`paho.mqtt.euphoria`)

Eclipse Paho MQTT C (`paho-mqtt3cs`, EDL-1.0 / BSD-3-Clause) wrapper with static **OpenSSL 3.5.0** TLS/WSS support and channel-integrated async callbacks for **Threaded Euphoria**.

## API Layers

Include `ext/mqtt/mqtt.e` to access all layers from one entrypoint, or include a specific module directly:

| Layer | Module / Namespace | Mode & When to Use | Entry Functions |
| :--- | :--- | :--- | :--- |
| **Layer 1 — Simple / Threaded** | `ext/mqtt/mqtt.e` (or `ext/mqtt/mqtt_threaded.e`), `namespace mqtt_threaded` | **Recommended default.** Async channel-driven API (`std/thread.e`), zero raw structs/pointers, works directly in `chan_select()` with timers, multiple brokers, or `eu-lvgl`. | `mqtt_open`, `mqtt_sub`, `mqtt_unsub`, `mqtt_pub`, `mqtt_wait`, `mqtt_recv`, `mqtt_is_connected`, `mqtt_msg_chan`, `mqtt_event_chan`, `mqtt_close` |
| **Layer 2a — Complete Synchronous** | `ext/mqtt/paho_mqtt.e`, `namespace MQTT` | Deterministic single-threaded polling (no background C thread). Full control over `CO_*` options, LWT, persistence, failover URIs, `SSLOptions`, and tracing. | `MQTTClient_create`, `MQTTClient_connect`, `MQTTClient_publish`, `MQTTClient_receive`, `MQTTClient_yield`, `MQTTClient_subscribeMany`, `MQTTClient_waitForCompletion` |
| **Layer 2b — Complete Async Callbacks** | `ext/mqtt/paho_mqtt.e`, `namespace MQTT` | Low-level raw callbacks invoked on Paho's background C thread (auto-attached by Threaded Euphoria) with custom C-heap context pointers. | `MQTTClient_setCallbacks`, `MQTTClient_setCallbacksWithContext`, `default_sslOptions`, `MA_*` |
| **Utility — Loader** | `ext/mqtt/loader.e`, `namespace mqtt_loader` | Zero-config shared-library loader (`paho-mqtt3cs` with `paho-mqtt3c` fallback), bundled `cacert.pem` lookup, and 32/64-bit FFI helpers. | `load_paho_mqtt_library`, `get_paho_mqtt_dll`, `paho_has_ssl`, `paho_loaded_library`, `find_ext_cacert`, `c_sym`, `peek_address`, `poke_address` |

> **Mutual Exclusion Rule:** Do **not** mix synchronous `MQTTClient_receive()` (Layer 2a) with active callback clients (`mqtt_open()` in Layer 1 or `MQTTClient_setCallbacks*()` in Layer 2b) in the same OS process — Paho C starts a process-global background thread once callbacks are active, causing `MQTTClient_receive()` to return `-1`.

## Quick Start (Layer 1 — Simple / Threaded)

```euphoria
include ext/mqtt/mqtt.e

object c = mqtt_open("tcp://127.0.0.1:1883", "sensor_01")
if sequence(c) then
    {} = mqtt_sub(c, "sensors/#", 1)
    {} = mqtt_pub(c, "sensors/temp", "24.2", 1)
    object msg = mqtt_recv(c, 5000)
    if sequence(msg) then
        printf(1, "[%s] %s\n", {msg[RE_TOPICNAME], msg[RE_MESSAGE]})
    end if
    mqtt_close(c)
end if
```

## Documentation

- [API Reference](./API.md) — Complete reference for `mqtt.e`, Layer 1 (`mqtt_threaded.e`), Layer 2 (`paho_mqtt.e`), and `loader.e`
- [Threading & Concurrency Guide](./THREADING.md) — Safe usage with `std/thread.e`
- [Demos](../../../demo/ext/mqtt/README.md) — Progressive runnable examples
