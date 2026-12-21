-- TLS/SSL subscriber demo using Layer 1 `mqtt_open()` (`paho-mqtt3cs`).
--
-- If no CA file is supplied, `paho.mqtt.euphoria` automatically falls back
-- to `<eu_root>/lib/cacert.pem` (bundled Mozilla CA root certificates).
--
-- Usage:
--   eui demo/ext/mqtt/tls_subscriber.ex [ssl://localhost:8883] [topic] [ca_pem]

include ext/mqtt/mqtt.e

sequence cmd = command_line()
sequence URI = "ssl://localhost:8883"
sequence TOPIC = "demo/tls/#"
sequence opts = {{"verify_cert", 1}, {"verify_host", 1}}

if length(cmd) >= 3 then URI = cmd[3] end if
if length(cmd) >= 4 then TOPIC = cmd[4] end if
if length(cmd) >= 5 then opts = append(opts, {"trust_store", cmd[5]}) end if

if not paho_has_ssl() then
	puts(2, "Loaded Paho library does not support TLS (expected paho-mqtt3cs).\n")
	abort(1)
end if

object c = mqtt_open(URI, "demo_tls_sub", opts)
if atom(c) then
	printf(2, "TLS connect failed: %s\n", {MQTTClient_strerror(c)})
	abort(1)
end if

printf(1, "Connected securely to %s using %s\n", {URI, paho_loaded_library()})
atom sub_rc = mqtt_sub(c, TOPIC, 1)
if sub_rc != MQTTCLIENT_SUCCESS then
	printf(2, "Subscribe failed: %s\n", {MQTTClient_strerror(sub_rc)})
	mqtt_close(c)
	abort(1)
end if

object msg = mqtt_recv(c, 5000)
if sequence(msg) then
	printf(1, "[%s] %s\n", {msg[RE_TOPICNAME], msg[RE_MESSAGE]})
elsif msg = 0 then
	puts(1, "No message received within 5 seconds.\n")
else
	puts(1, "Connection closed.\n")
end if

mqtt_close(c)
