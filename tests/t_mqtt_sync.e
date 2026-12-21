-- Synchronous MQTT test suite (QoS 0/1/2, wildcards, LWT, persistence, reconnect).
-- Runs in its own process so Paho C stays in synchronous mode.

include std/unittest.e
include std/filesys.e
include std/os.e
include std/text.e
include ext/mqtt/paho_mqtt.e

function env_str(sequence name, sequence fallback)
	object v = getenv(name)
	if sequence(v) and length(v) > 0 then
		return v
	end if
	return fallback
end function

sequence TCP_URI = sprintf("tcp://127.0.0.1:%s", {env_str("MQTT_TEST_PORT", "1883")})
sequence PREFIX = sprintf("eu_sync_%d", {rand(1000000)})

MQTTClient_global_init()
test_equal("MQTTClient_isGlobalInitialized()", 1, MQTTClient_isGlobalInitialized())
test_true("getVersionInfo returns entries", length(MQTTClient_getVersionInfo()) > 0)
test_true("strerror returns text", length(MQTTClient_strerror(MQTTCLIENT_SUCCESS)) > 0)

-- 1) QoS 0 / 1 / 2 + retained + subscribeMany / unsubscribeMany + wildcards (+, #)
atom sub = MQTTClient_create(TCP_URI, PREFIX & "_sub", MQTTCLIENT_PERSISTENCE_NONE)
test_true("sub created", sub > 0)
test_equal("sub connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(sub))
test_equal("sub isConnected", 1, MQTTClient_isConnected(sub))
test_equal("subscribeMany wildcards", MQTTCLIENT_SUCCESS,
	MQTTClient_subscribeMany(sub, {{PREFIX & "/+/temp", 1}, {PREFIX & "/deep/#", 2}}))

atom pub = MQTTClient_create(TCP_URI, PREFIX & "_pub", MQTTCLIENT_PERSISTENCE_NONE)
test_true("pub created", pub > 0)
test_equal("pub connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(pub))

-- QoS 0
test_equal("pub qos0", 0, MQTTClient_publish(pub, PREFIX & "/room1/temp", "21.0", 0, 0))
-- QoS 1
atom t1 = MQTTClient_publish(pub, PREFIX & "/room2/temp", "22.5", 1, 0)
test_true("pub qos1 tok > 0", t1 > 0)
test_equal("wait qos1", MQTTCLIENT_SUCCESS, MQTTClient_waitForCompletion(pub, t1, 5))
-- QoS 2
atom t2 = MQTTClient_publish(pub, PREFIX & "/deep/a/b", "qos2-data", 2, 0)
test_true("pub qos2 tok > 0", t2 > 0)
test_equal("wait qos2", MQTTCLIENT_SUCCESS, MQTTClient_waitForCompletion(pub, t2, 5))

integer got_q0 = 0, got_q1 = 0, got_q2 = 0
for i = 1 to 5 do
	object m = MQTTClient_receive(sub, 2)
	if atom(m) then
		exit
	end if
	if equal(m[RE_TOPICNAME], PREFIX & "/room1/temp") and equal(m[RE_MESSAGE], "21.0") then
		got_q0 = 1
	elsif equal(m[RE_TOPICNAME], PREFIX & "/room2/temp") and equal(m[RE_MESSAGE], "22.5") then
		got_q1 = 1
	elsif equal(m[RE_TOPICNAME], PREFIX & "/deep/a/b") and equal(m[RE_MESSAGE], "qos2-data") then
		got_q2 = 1
	end if
end for
test_equal("got qos0 wildcard +", 1, got_q0)
test_equal("got qos1 wildcard +", 1, got_q1)
test_equal("got qos2 wildcard #", 1, got_q2)

-- Timeout returns MQTTCLIENT_RECEIVE_TIMEOUT (1)
test_equal("receive timeout", MQTTCLIENT_RECEIVE_TIMEOUT, MQTTClient_receive(sub, 0.2))

-- Pending delivery tokens returns sequence
object pending = MQTTClient_getPendingDeliveryTokens(pub)
test_true("pending tokens is sequence", sequence(pending))

-- Clear retained test
sequence ret_topic = PREFIX & "/retained"
atom tr = MQTTClient_publish(pub, ret_topic, "sticky", 1, 1)
test_equal("wait retained pub", MQTTCLIENT_SUCCESS, MQTTClient_waitForCompletion(pub, tr, 5))
atom rsub = MQTTClient_create(TCP_URI, PREFIX & "_rsub", MQTTCLIENT_PERSISTENCE_NONE)
test_equal("rsub connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(rsub))
test_equal("rsub subscribe", MQTTCLIENT_SUCCESS, MQTTClient_subscribe(rsub, ret_topic, 1))
object rmsg = MQTTClient_receive(rsub, 3)
test_true("got retained msg", sequence(rmsg))
if sequence(rmsg) then
	test_equal("retained payload", "sticky", rmsg[RE_MESSAGE])
	test_equal("retained flag", 1, rmsg[RE_RETAINED])
end if
{} = MQTTClient_disconnect(rsub, 2)
MQTTClient_destroy(rsub)
-- Clear retained
atom tclr = MQTTClient_publish(pub, ret_topic, "", 1, 1)
test_equal("clear retained wait", MQTTCLIENT_SUCCESS, MQTTClient_waitForCompletion(pub, tclr, 5))

-- unsubscribeMany
test_equal("unsubscribeMany", MQTTCLIENT_SUCCESS,
	MQTTClient_unsubscribeMany(sub, {PREFIX & "/+/temp", PREFIX & "/deep/#"}))

-- 2) Disk persistence + persistent session (cleansession = 0) + reconnect
sequence pdir = env_str("MQTT_TEST_PERSIST_DIR", "")
if length(pdir) > 0 then
	sequence persist_topic = PREFIX & "/persist"
	atom psub = MQTTClient_create(TCP_URI, PREFIX & "_psub", MQTTCLIENT_PERSISTENCE_DEFAULT, pdir)
	test_true("persist sub created", psub > 0)
	sequence popts = default_connectOptions
	popts[CO_CLEANSESSION] = 0
	test_equal("persist sub connect 1", MQTTCLIENT_SUCCESS, MQTTClient_connect(psub, popts))
	test_equal("persist sub subscribe", MQTTCLIENT_SUCCESS, MQTTClient_subscribe(psub, persist_topic, 1))
	{} = MQTTClient_disconnect(psub, 2)
	MQTTClient_destroy(psub)

	-- Publish while subscriber is offline
	atom tpo = MQTTClient_publish(pub, persist_topic, "queued-while-offline", 1, 0)
	test_equal("offline pub wait", MQTTCLIENT_SUCCESS, MQTTClient_waitForCompletion(pub, tpo, 5))

	-- Reconnect with cleansession = 0
	psub = MQTTClient_create(TCP_URI, PREFIX & "_psub", MQTTCLIENT_PERSISTENCE_DEFAULT, pdir)
	test_equal("persist sub reconnect", MQTTCLIENT_SUCCESS, MQTTClient_connect(psub, popts))
	object pmsg = MQTTClient_receive(psub, 5)
	test_true("received offline queued msg", sequence(pmsg))
	if sequence(pmsg) then
		test_equal("offline msg payload", "queued-while-offline", pmsg[RE_MESSAGE])
	end if
	{} = MQTTClient_disconnect(psub, 2)
	MQTTClient_destroy(psub)
end if

-- 3) Last Will and Testament (LWT) configuration path
sequence will_opts = default_willOptions
will_opts[WL_TOPIC] = PREFIX & "/status"
will_opts[WL_MESSAGE] = "offline"
will_opts[WL_RETAINED] = 1
will_opts[WL_QOS] = 1
sequence lwt_conn = default_connectOptions
lwt_conn[CO_WILL] = will_opts
atom lwt_c = MQTTClient_create(TCP_URI, PREFIX & "_lwt", MQTTCLIENT_PERSISTENCE_NONE)
test_equal("lwt connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(lwt_c, lwt_conn))
MQTTClient_yield()
{} = MQTTClient_disconnect(lwt_c, 2)
MQTTClient_destroy(lwt_c)

{} = MQTTClient_disconnect(pub, 2)
MQTTClient_destroy(pub)
{} = MQTTClient_disconnect(sub, 2)
MQTTClient_destroy(sub)

test_report()
