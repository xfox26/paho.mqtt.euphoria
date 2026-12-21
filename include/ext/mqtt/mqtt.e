-- Public entrypoint for paho.mqtt.euphoria (eu-mqtt).
--
-- Layer 1 — Simple, thread-safe "Euphoria style" API (`mqtt_threaded.e`):
--   include ext/mqtt/mqtt.e
--
--   object c = mqtt_open("tcp://127.0.0.1:1883", "sensor_01")
--   if sequence(c) then
--       {} = mqtt_sub(c, "sensors/#", 1)
--       {} = mqtt_pub(c, "sensors/temp", "24.2", 1)
--       object msg = mqtt_recv(c, 5000)
--       if sequence(msg) then
--           printf(1, "[%s] %s\n", {msg[RE_TOPICNAME], msg[RE_MESSAGE]})
--       end if
--       mqtt_close(c)
--   end if
--
-- Layer 2 — Full Eclipse Paho MQTT C API (`paho_mqtt.e`, namespace `MQTT`):
--   All `MQTTClient_*` routines, `default_connectOptions`, `default_sslOptions`,
--   `default_willOptions`, and raw async callbacks (`MQTTClient_setCallbacks*`).

namespace mqtt

public include ext/mqtt/loader.e
public include ext/mqtt/paho_mqtt.e
public include ext/mqtt/mqtt_threaded.e
