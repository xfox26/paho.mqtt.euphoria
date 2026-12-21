# eu-mqtt (`paho.mqtt.euphoria`)

Eclipse Paho MQTT C (`paho-mqtt3cs`, EDL-1.0 / BSD-3-Clause) wrapper with static OpenSSL 3.5.0 TLS/WSS support and channel-integrated async callbacks for **Threaded Euphoria**.

## Highlights

- **2-layer API:** simple channel-based Layer 1 (`mqtt_open`, `mqtt_sub`, `mqtt_pub`, `mqtt_recv`, `mqtt_close`) plus full Layer 2 `MQTTClient_*` and `MQTTClient_SSLOptions` control.
- **Native TLS/SSL/WSS:** statically linked OpenSSL 3.5.0 (`paho-mqtt3cs`) with bundled Mozilla `cacert.pem` auto-fallback via `find_ext_cacert()`.
- **Thread-safe async callbacks:** `messageArrived`, `deliveryComplete`, and `connectionLost` run on Paho's background C thread (auto-attached by Threaded Euphoria) with C-heap callback contexts and safe shutdown (`[RISK-020]`).
- **Self-contained binary in `lib/`:** zero external runtime OpenSSL, `libgcc`, or `libwinpthread` dependencies across all 6 target platforms.

## Quick Start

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

- [API Reference](./API.md) — Simple Layer 1 + Full Layer 2 reference
- [Threading & Concurrency Guide](./THREADING.md) — Safe usage with `std/thread.e`
- [Demos](../../../demo/ext/mqtt/README.md) — Progressive runnable examples
