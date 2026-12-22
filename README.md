# paho.mqtt.euphoria (`eu-mqtt`)

[Eclipse Paho MQTT C](https://github.com/eclipse-paho/paho.mqtt.c) (`paho-mqtt3cs`, static **OpenSSL 3.5.0**) extension for **Threaded Euphoria**, supporting TCP, TLS (`ssl://`), WebSockets (`ws://` / `wss://`), channel-based async messaging, and full synchronous compatibility across 6 platforms.

## API Layers

Include `ext/mqtt/mqtt.e` to pull in all layers at once, or include a specific module directly:

| Layer | Module / Namespace | Mode & Best For | Key API |
| :--- | :--- | :--- | :--- |
| **Layer 1 — Simple / Threaded** | `ext/mqtt/mqtt.e` (or `ext/mqtt/mqtt_threaded.e`), `namespace mqtt_threaded` | **Recommended default.** Channel-driven (`std/thread.e`), zero raw structs/pointers, ready for `chan_select()` with timers, multiple brokers, or `eu-lvgl`. | `mqtt_open`, `mqtt_sub`, `mqtt_unsub`, `mqtt_pub`, `mqtt_wait`, `mqtt_recv`, `mqtt_is_connected`, `mqtt_msg_chan`, `mqtt_event_chan`, `mqtt_close` |
| **Layer 2a — Complete Synchronous** | `ext/mqtt/paho_mqtt.e`, `namespace MQTT` | Deterministic single-threaded polling (no background thread). Full access to `CO_*`, LWT, disk persistence, failover URIs, `SSLOptions`, and tracing. | `MQTTClient_create`, `MQTTClient_connect`, `MQTTClient_publish`, `MQTTClient_receive`, `MQTTClient_yield`, `MQTTClient_subscribeMany`, `MQTTClient_waitForCompletion` |
| **Layer 2b — Complete Async Callbacks** | `ext/mqtt/paho_mqtt.e`, `namespace MQTT` | Raw Paho callbacks on Paho's background C thread (auto-attached by Threaded Euphoria) with custom C-heap context pointers. | `MQTTClient_setCallbacks`, `MQTTClient_setCallbacksWithContext`, `default_sslOptions`, `MA_*` |
| **Utility — Loader** | `ext/mqtt/loader.e`, `namespace mqtt_loader` | Zero-config shared-library resolution (`paho-mqtt3cs` with `paho-mqtt3c` fallback), bundled `cacert.pem` lookup, and 32/64-bit FFI helpers. | `load_paho_mqtt_library`, `get_paho_mqtt_dll`, `paho_has_ssl`, `paho_loaded_library`, `find_ext_cacert`, `c_sym`, `peek_address`, `poke_address` |

## Features

- **Self-contained TLS/SSL/WSS:** `paho-mqtt3cs` compiled with static OpenSSL 3.5.0 (`-static-libgcc` on MinGW, zero extra runtime DLLs) and automatic `<eu_root>/lib/cacert.pem` fallback.
- **Thread-safe foreign-thread callbacks:** `messageArrived`, `deliveryComplete`, and `connectionLost` run on Paho's background C thread (auto-attached by Threaded Euphoria) using C-heap callback contexts and deadlock-free shutdown (`[RISK-020]`).
- **6 release targets:** `linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm`, `windows-x64`, `windows-x86`.

## Quick Start (Layer 1 — Channel-Based)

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

## Quick Start (TLS with `cacert.pem` Auto-Fallback)

```euphoria
include ext/mqtt/mqtt.e

object c = mqtt_open("ssl://broker.example.com:8883", "tls_client", {
    {"verify_cert", 1},
    {"verify_host", 1}
})
```

## Repository Layout (`SPEC_BUNDLE.md`)

```text
├── lib/                 # Shared libraries (paho-mqtt3cs) + cacert.pem in releases
├── include/ext/mqtt/
│   ├── mqtt.e           # Public entrypoint (Layer 1 + Layer 2 re-exports)
│   ├── mqtt_threaded.e  # Layer 1 channel-based API
│   ├── paho_mqtt.e      # Layer 2 full Paho MQTT C API + SSLOptions + callbacks
│   └── loader.e         # Zero-config portable shared-library & cacert.pem loader
├── demo/ext/mqtt/       # Progressive runnable examples
├── docs/ext/mqtt/       # README.md, API.md (generated), THREADING.md
├── tests/               # Ephemeral Mosquitto TCP+TLS test suite (run_tests.py)
└── scripts/             # 6-arch static OpenSSL 3.5.0 + paho-mqtt3cs build script
```

## Running Tests

Requires `mosquitto` and `openssl`:

```bash
python3 tests/run_tests.py --mode both \
  --eui /path/to/eui --euc /path/to/euc \
  --eudir /path/to/teu --lib /path/to/eu.a \
  --extra-cflags=-std=gnu17
```

## Important Paho C Notes

- Do **not** mix synchronous `MQTTClient_receive()` with active `MQTTClient_setCallbacks*()` / `mqtt_open()` clients in the same process — Paho C starts a process-global background thread once callbacks are active, causing `MQTTClient_receive()` to return `-1`.
- When using `MQTTClient_setCallbacks*()`, `rid_messageArrived` must be `>= 0`.
- Callbacks run on Paho's background C thread: communicate state exclusively via `chan_send()`, `chan_try_send()`, `thread_send()`, `shared_*`, or `mutex_*`.

## Documentation

- [Extension Overview](docs/ext/mqtt/README.md)
- [API Reference](docs/ext/mqtt/API.md)
- [Threading & Concurrency Guide](docs/ext/mqtt/THREADING.md)
- [Demos](demo/ext/mqtt/README.md)
- [Changelog](CHANGELOG.md)
- [Third-Party Notices](THIRD_PARTY_NOTICES.txt)

## License

Wrapper code is licensed under the [MIT License](LICENSE). Bundled third-party components (`paho.mqtt.c` EDL-1.0, OpenSSL 3.5.0 Apache-2.0, Mozilla `cacert.pem` MPL-2.0) are documented in [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt).
