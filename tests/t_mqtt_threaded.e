-- Layer 1 threaded API test suite (`ext/mqtt/mqtt.e` / `mqtt_threaded.e`).
-- Covers multi-broker `chan_select()`, external fan-in bridge (`"out_chan"`),
-- TLS shortcut options, and concurrent `mqtt_close()` stress (`[RISK-020]`).

include std/unittest.e
include std/os.e
include std/thread.e
include ext/mqtt/mqtt.e

function env_str(sequence name, sequence fallback)
	object v = getenv(name)
	if sequence(v) and length(v) > 0 then
		return v
	end if
	return fallback
end function

sequence TCP_URI = sprintf("tcp://127.0.0.1:%s", {env_str("MQTT_TEST_PORT", "1883")})
sequence TLS_PORT = env_str("MQTT_TEST_TLS_PORT", "")
sequence CA_FILE = env_str("MQTT_TEST_CA", "")
sequence PREFIX = sprintf("eu_thr_%d", {rand(1000000)})

-- 1) Basic open / sub / pub / wait / recv / poll / timeout / close
object c1 = mqtt_open(TCP_URI, PREFIX & "_c1")
test_true("mqtt_open c1 succeeded", sequence(c1))
test_equal("mqtt_is_connected c1", 1, mqtt_is_connected(c1))
test_equal("mqtt_sub c1", MQTTCLIENT_SUCCESS, mqtt_sub(c1, PREFIX & "/basic", 1))
test_equal("mqtt_recv poll empty", 0, mqtt_recv(c1, 0))
test_equal("mqtt_recv timeout", 0, mqtt_recv(c1, 100))

atom tok = mqtt_pub(c1, PREFIX & "/basic", "hello-layer1", 1, 0)
test_true("mqtt_pub qos1 tok > 0", tok > 0)
test_equal("mqtt_wait qos1", MQTTCLIENT_SUCCESS, mqtt_wait(c1, tok, 5))

object m1 = mqtt_recv(c1, 5000)
test_true("mqtt_recv returned tuple", sequence(m1))
if sequence(m1) then
	test_equal("topic match", PREFIX & "/basic", m1[RE_TOPICNAME])
	test_equal("payload match", "hello-layer1", m1[RE_MESSAGE])
	test_equal("qos match", 1, m1[RE_QOS])
end if

-- Check delivery event arrived on event_chan
sequence ev_sel = chan_select({{SELECT_RECV, mqtt_event_chan(c1)}}, 5)
test_equal("delivery event received", SELECT_RECV, ev_sel[1])
if ev_sel[1] = SELECT_RECV then
	test_equal("event kind = delivery", "delivery", ev_sel[3][MQ_EVT_KIND])
	test_equal("event token matches", tok, ev_sel[3][MQ_EVT_DATA])
end if

test_equal("mqtt_unsub c1", MQTTCLIENT_SUCCESS, mqtt_unsub(c1, PREFIX & "/basic"))

-- 2) Multi-broker / multi-client chan_select() + external fan-in bridge
atom ext_ch = chan_create(64)
object b1 = mqtt_open(TCP_URI, PREFIX & "_b1", {{"out_chan", ext_ch}})
object b2 = mqtt_open(TCP_URI, PREFIX & "_b2", {{"out_chan", ext_ch}})
test_true("b1 opened", sequence(b1))
test_true("b2 opened", sequence(b2))
test_equal("b1 sub", MQTTCLIENT_SUCCESS, mqtt_sub(b1, PREFIX & "/b1", 0))
test_equal("b2 sub", MQTTCLIENT_SUCCESS, mqtt_sub(b2, PREFIX & "/b2", 0))

atom pub_b1_rc = mqtt_pub(c1, PREFIX & "/b1", "from-b1", 0)
atom pub_b2_rc = mqtt_pub(c1, PREFIX & "/b2", "from-b2", 0)
test_equal("pub b1 ok", 0, pub_b1_rc)
test_equal("pub b2 ok", 0, pub_b2_rc)

integer got_b1 = 0
integer got_b2 = 0
for i = 1 to 2 do
	sequence sel = chan_select({
		{SELECT_RECV, mqtt_msg_chan(b1)},
		{SELECT_RECV, mqtt_msg_chan(b2)}
	}, 5)
	if sel[1] = SELECT_RECV then
		if sel[2] = 1 and equal(sel[3][RE_MESSAGE], "from-b1") then
			got_b1 = 1
		elsif sel[2] = 2 and equal(sel[3][RE_MESSAGE], "from-b2") then
			got_b2 = 1
		end if
	end if
end for
test_equal("chan_select got b1", 1, got_b1)
test_equal("chan_select got b2", 1, got_b2)

-- External fan-in channel received both tagged messages
integer ext_b1 = 0, ext_b2 = 0
for i = 1 to 2 do
	sequence sel = chan_select({{SELECT_RECV, ext_ch}}, 5)
	if sel[1] = SELECT_RECV then
		if equal(sel[3][MQM_CLIENT_ID], PREFIX & "_b1") and equal(sel[3][MQM_PAYLOAD], "from-b1") then
			ext_b1 = 1
		elsif equal(sel[3][MQM_CLIENT_ID], PREFIX & "_b2") and equal(sel[3][MQM_PAYLOAD], "from-b2") then
			ext_b2 = 1
		end if
	end if
end for
test_equal("out_chan bridge got b1", 1, ext_b1)
test_equal("out_chan bridge got b2", 1, ext_b2)

mqtt_close(b1)
mqtt_close(b2)
chan_destroy(ext_ch)

-- 3) TLS via Layer 1 convenience options
if length(TLS_PORT) > 0 and length(CA_FILE) > 0 then
	sequence tls_uri = sprintf("ssl://localhost:%s", {TLS_PORT})
	object ct = mqtt_open(tls_uri, PREFIX & "_tls", {
		{"trust_store", CA_FILE},
		{"verify_cert", 1},
		{"verify_host", 1}
	})
	test_true("mqtt_open TLS succeeded", sequence(ct))
	if sequence(ct) then
		test_equal("TLS sub", MQTTCLIENT_SUCCESS, mqtt_sub(ct, PREFIX & "/tls", 1))
		atom tt = mqtt_pub(ct, PREFIX & "/tls", "layer1-tls", 1)
		test_equal("TLS wait", MQTTCLIENT_SUCCESS, mqtt_wait(ct, tt, 5))
		object tm = mqtt_recv(ct, 5000)
		test_true("TLS recv tuple", sequence(tm))
		if sequence(tm) then
			test_equal("TLS payload", "layer1-tls", tm[RE_MESSAGE])
		end if
		mqtt_close(ct)
	end if
end if

-- 4) Concurrent mqtt_close() stress test under active message burst ([RISK-020])
for cycle = 1 to 15 do
	object cs = mqtt_open(TCP_URI, sprintf("%s_stress_%d", {PREFIX, cycle}), {
		{"chan_cap", 8},
		{"event_cap", 4}
	})
	test_true(sprintf("stress open %d", {cycle}), sequence(cs))
	if sequence(cs) then
		{} = mqtt_sub(cs, PREFIX & "/stress", 0)
		for j = 1 to 20 do
			{} = mqtt_pub(c1, PREFIX & "/stress", sprintf("c%d-m%d", {cycle, j}), 0)
		end for
		-- Close immediately while Paho's background thread is actively receiving
		mqtt_close(cs, 1)
	end if
end for

mqtt_close(c1)

-- 5) Error return on unreachable broker (does not crash VM)
object c_fail = mqtt_open("tcp://127.0.0.1:1", PREFIX & "_fail", {{"connect_timeout", 1}})
test_true("unreachable broker returns negative error", atom(c_fail) and c_fail < 0)

test_report()
