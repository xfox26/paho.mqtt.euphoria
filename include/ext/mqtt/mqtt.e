--**
-- Umbrella public entrypoint for `paho.mqtt.euphoria` (`eu-mqtt`).
-- Re-exports all three modules so a single `include ext/mqtt/mqtt.e` provides
-- both the simple channel-based API and the full Eclipse Paho MQTT C API.
--
-- ### API Layers Overview
--
-- | Layer | Include / Namespace | Style & Best For | Key API |
-- | :--- | :--- | :--- | :--- |
-- | **Layer 1 — Simple / Threaded** | `ext/mqtt/mqtt.e` (or `ext/mqtt/mqtt_threaded.e`), `namespace mqtt_threaded` | Recommended default. Channel-driven (`std/thread.e`), zero raw structs/pointers, works directly with `chan_select()` alongside timers, multiple brokers, or `eu-lvgl`. | `mqtt_open`, `mqtt_sub`, `mqtt_unsub`, `mqtt_pub`, `mqtt_wait`, `mqtt_recv`, `mqtt_is_connected`, `mqtt_msg_chan`, `mqtt_event_chan`, `mqtt_close` |
-- | **Layer 2a — Complete Synchronous** | `ext/mqtt/paho_mqtt.e`, `namespace MQTT` | Deterministic single-threaded polling (no Paho background thread). Full access to `CO_*` connect options, LWT, disk persistence, failover URIs, `SSLOptions`, and trace callback. | `MQTTClient_create`, `MQTTClient_connect`, `MQTTClient_publish`, `MQTTClient_receive`, `MQTTClient_yield`, `MQTTClient_subscribeMany`, `MQTTClient_waitForCompletion` |
-- | **Layer 2b — Complete Async Callbacks** | `ext/mqtt/paho_mqtt.e`, `namespace MQTT` | Low-level raw callbacks invoked on Paho's internal C thread (auto-attached by Threaded Euphoria) with custom C-heap context pointers. | `MQTTClient_setCallbacks`, `MQTTClient_setCallbacksWithContext`, `default_sslOptions`, `MA_*` |
-- | **Utility — Loader** | `ext/mqtt/loader.e`, `namespace mqtt_loader` | Zero-config shared-library resolution (`paho-mqtt3cs` with `paho-mqtt3c` fallback), bundled `cacert.pem` lookup, and 32/64-bit FFI helpers. | `load_paho_mqtt_library`, `get_paho_mqtt_dll`, `paho_has_ssl`, `paho_loaded_library`, `find_ext_cacert`, `c_sym`, `peek_address`, `poke_address` |
--
-- > **Important:** Do **not** mix synchronous `MQTTClient_receive()` (Layer 2a)
-- > with active callback clients (`mqtt_open()` in Layer 1 or
-- > `MQTTClient_setCallbacks*()` in Layer 2b) in the same OS process. Once any
-- > client connects with callbacks enabled, Paho C runs a process-global
-- > background thread and `MQTTClient_receive()` returns `-1`.

namespace mqtt

public include ext/mqtt/loader.e
public include ext/mqtt/paho_mqtt.e
public include ext/mqtt/mqtt_threaded.e
