-- TLS/SSL test suite (`paho-mqtt3cs` with `MQTTClient_SSLOptions`).
-- Expects MQTT_TEST_TLS_PORT and MQTT_TEST_CA pointing to a broker cert CA
-- signed for SAN DNS:localhost,IP:127.0.0.1.

include std/unittest.e
include std/machine.e
include std/os.e
include std/thread.e
include ext/mqtt/loader.e
include ext/mqtt/paho_mqtt.e

function env_str(sequence name, sequence fallback)
	object v = getenv(name)
	if sequence(v) and length(v) > 0 then
		return v
	end if
	return fallback
end function

sequence TLS_URI = sprintf("ssl://localhost:%s", {env_str("MQTT_TEST_TLS_PORT", "8883")})
sequence CA_FILE = env_str("MQTT_TEST_CA", "")
sequence PREFIX = sprintf("eu_tls_%d", {rand(1000000)})

test_equal("paho_has_ssl() = 1", 1, paho_has_ssl())

function on_tls_msg(atom user_ctx, sequence topic, sequence msg)
	{} = topic
	atom target = peek_address(user_ctx)
	{} = chan_send(target, msg[MA_PAYLOAD])
	return 1
end function

-- 1) Explicit trustStore + verify=1 + TLS 1.2+
if length(CA_FILE) > 0 then
	atom c_tls = MQTTClient_create(TLS_URI, PREFIX & "_explicit", MQTTCLIENT_PERSISTENCE_NONE)
	sequence opts = default_connectOptions
	sequence ssl = default_sslOptions
	ssl[SO_TRUSTSTORE] = CA_FILE
	ssl[SO_ENABLESERVERCERTAUTH] = 1
	ssl[SO_VERIFY] = 1
	ssl[SO_SSLVERSION] = MQTT_SSL_VERSION_TLS_1_2
	opts[CO_SSL] = ssl
	test_equal("tls explicit CA connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(c_tls, opts))
	test_equal("tls subscribe", MQTTCLIENT_SUCCESS, MQTTClient_subscribe(c_tls, PREFIX & "/msg", 1))

	atom c_pub = MQTTClient_create(TLS_URI, PREFIX & "_pub", MQTTCLIENT_PERSISTENCE_NONE)
	test_equal("tls pub connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(c_pub, opts))
	atom tok = MQTTClient_publish(c_pub, PREFIX & "/msg", "encrypted-ok", 1, 0)
	test_equal("tls pub wait", MQTTCLIENT_SUCCESS, MQTTClient_waitForCompletion(c_pub, tok, 5))

	object m = MQTTClient_receive(c_tls, 5)
	test_true("tls received message", sequence(m))
	if sequence(m) then
		test_equal("tls payload", "encrypted-ok", m[RE_MESSAGE])
	end if
	{} = MQTTClient_disconnect(c_pub, 2)
	MQTTClient_destroy(c_pub)
	{} = MQTTClient_disconnect(c_tls, 2)
	MQTTClient_destroy(c_tls)
end if

-- 2) Zero-config find_ext_cacert() auto-fallback when lib/cacert.pem exists
sequence bundled_ca = find_ext_cacert()
if length(bundled_ca) > 0 and equal(env_str("MQTT_TEST_AUTO_CA", "0"), "1") then
	atom c_auto = MQTTClient_create(TLS_URI, PREFIX & "_auto", MQTTCLIENT_PERSISTENCE_NONE)
	test_equal("tls auto cacert.pem connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(c_auto))
	{} = MQTTClient_disconnect(c_auto, 2)
	MQTTClient_destroy(c_auto)
end if

-- 3) Reject invalid/missing CA when enableServerCertAuth = 1
atom c_bad = MQTTClient_create(TLS_URI, PREFIX & "_bad", MQTTCLIENT_PERSISTENCE_NONE)
sequence bad_opts = default_connectOptions
sequence bad_ssl = default_sslOptions
bad_ssl[SO_ENABLESERVERCERTAUTH] = 1
bad_ssl[SO_DISABLEDEFAULTTRUSTSTORE] = 1
bad_ssl[SO_TRUSTSTORE] = "/nonexistent/eu_mqtt_invalid_ca.pem"
bad_opts[CO_SSL] = bad_ssl
test_true("tls bad CA fails connect", MQTTClient_connect(c_bad, bad_opts) != MQTTCLIENT_SUCCESS)
MQTTClient_destroy(c_bad)

-- 4) Allow self-signed when enableServerCertAuth = 0
atom c_nv = MQTTClient_create(TLS_URI, PREFIX & "_nv", MQTTCLIENT_PERSISTENCE_NONE)
sequence nv_opts = default_connectOptions
sequence nv_ssl = default_sslOptions
nv_ssl[SO_ENABLESERVERCERTAUTH] = 0
nv_opts[CO_SSL] = nv_ssl
test_equal("tls noverify connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(c_nv, nv_opts))
{} = MQTTClient_disconnect(c_nv, 2)
MQTTClient_destroy(c_nv)

-- 5) TLS + async callbacks together (after sync MQTTClient_receive tests finish)
if length(CA_FILE) > 0 then
	atom ch = chan_create(16)
	atom ctx = allocate_data(8)
	poke_address(ctx, ch)

	atom c_asub = MQTTClient_create(TLS_URI, PREFIX & "_asub", MQTTCLIENT_PERSISTENCE_NONE)
	test_equal("tls async setCallbacks", MQTTCLIENT_SUCCESS,
		MQTTClient_setCallbacksWithContext(c_asub, ctx, routine_id("on_tls_msg"), -1, -1))
	sequence aopts = default_connectOptions
	sequence assl = default_sslOptions
	assl[SO_TRUSTSTORE] = CA_FILE
	assl[SO_ENABLESERVERCERTAUTH] = 1
	assl[SO_VERIFY] = 1
	aopts[CO_SSL] = assl
	test_equal("tls async connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(c_asub, aopts))
	test_equal("tls async subscribe", MQTTCLIENT_SUCCESS, MQTTClient_subscribe(c_asub, PREFIX & "/async", 1))

	atom c_apub = MQTTClient_create(TLS_URI, PREFIX & "_apub", MQTTCLIENT_PERSISTENCE_NONE)
	test_equal("tls apub connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(c_apub, aopts))
	atom atok = MQTTClient_publish(c_apub, PREFIX & "/async", "tls-async-ok", 1, 0)
	test_equal("tls apub wait", MQTTCLIENT_SUCCESS, MQTTClient_waitForCompletion(c_apub, atok, 5))

	sequence sel = chan_select({{SELECT_RECV, ch}}, 5)
	test_equal("tls async received", SELECT_RECV, sel[1])
	if sel[1] = SELECT_RECV then
		test_equal("tls async payload", "tls-async-ok", sel[3])
	end if

	{} = MQTTClient_disconnect(c_apub, 2)
	MQTTClient_destroy(c_apub)
	{} = MQTTClient_disconnect(c_asub, 2)
	MQTTClient_destroy(c_asub)
	free(ctx)
	chan_destroy(ch)
end if

test_report()
