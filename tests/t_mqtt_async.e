-- Asynchronous callback test suite (foreign C thread auto-attach under load).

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

function recv_timeout(atom ch, atom timeout_sec)
	sequence sel = chan_select({{SELECT_RECV, ch}}, timeout_sec)
	if sel[1] = SELECT_RECV and sel[2] = 1 then
		return {1, sel[3]}
	end if
	return {0, 0}
end function

sequence TCP_URI = sprintf("tcp://127.0.0.1:%s", {env_str("MQTT_TEST_PORT", "1883")})
sequence PREFIX = sprintf("eu_async_%d", {rand(1000000)})

constant BURST_COUNT = 500
constant g_msg_ch = chan_create(BURST_COUNT + 64)
constant g_dc_ch  = chan_create(BURST_COUNT + 64)
constant g_cl_ch  = chan_create(16)

function on_msg(sequence topic, sequence msg)
	{} = chan_send(g_msg_ch, {topic, msg})
	return 1
end function

function on_msg_noop(sequence topic, sequence msg)
	{} = topic
	{} = msg
	return 1
end function

procedure on_dc(integer token)
	{} = chan_try_send(g_dc_ch, token)
end procedure

procedure on_cl(sequence cause)
	{} = chan_try_send(g_cl_ch, cause)
end procedure

function on_msg_ctx(atom ctx, sequence topic, sequence msg)
	atom ch = peek_address(ctx)
	{} = chan_send(ch, {topic, msg})
	return 1
end function

-- 1) Callback contract: missing messageArrived returns MQTTCLIENT_FAILURE
atom sub = MQTTClient_create(TCP_URI, PREFIX & "_sub", MQTTCLIENT_PERSISTENCE_NONE)
test_equal("setCallbacks without ma fails", MQTTCLIENT_FAILURE,
	MQTTClient_setCallbacks(sub, -1, routine_id("on_dc"), routine_id("on_cl")))
test_equal("setCallbacks succeeds", MQTTCLIENT_SUCCESS,
	MQTTClient_setCallbacks(sub, routine_id("on_msg"), routine_id("on_dc"), routine_id("on_cl")))
test_equal("sub connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(sub))
test_equal("sub subscribe", MQTTCLIENT_SUCCESS, MQTTClient_subscribe(sub, PREFIX & "/#", 1))

atom pub = MQTTClient_create(TCP_URI, PREFIX & "_pub", MQTTCLIENT_PERSISTENCE_NONE)
test_equal("pub setCallbacks", MQTTCLIENT_SUCCESS,
	MQTTClient_setCallbacks(pub, routine_id("on_msg_noop"), routine_id("on_dc"), routine_id("on_cl")))
test_equal("pub connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(pub))

-- 2) Binary (embedded NUL), empty payload, and 500-message burst
sequence bin_data = {0, 1, 65, 0, 127, 255, 0}
atom t_bin = MQTTClient_publish(pub, PREFIX & "/bin", bin_data, 1, 0)
atom t_empty = MQTTClient_publish(pub, PREFIX & "/empty", "", 1, 0)
for i = 1 to BURST_COUNT do
	{} = MQTTClient_publish(pub, PREFIX & "/burst", sprintf("msg-%d", {i}), 0, 0)
end for

integer got_bin = 0, got_empty = 0, got_burst = 0
for i = 1 to BURST_COUNT + 2 do
	sequence r = recv_timeout(g_msg_ch, 10)
	if not r[1] then
		exit
	end if
	sequence topic = r[2][1]
	sequence msg = r[2][2]
	if equal(topic, PREFIX & "/bin") then
		test_equal("binary len", length(bin_data), msg[MA_PAYLOADLEN])
		test_equal("binary bytes", bin_data, msg[MA_PAYLOAD])
		test_equal("property array cleared after free", 0, msg[MA_PROPERTY_ARRAY])
		got_bin = 1
	elsif equal(topic, PREFIX & "/empty") then
		test_equal("empty len", 0, msg[MA_PAYLOADLEN])
		test_equal("empty payload", "", msg[MA_PAYLOAD])
		got_empty = 1
	elsif equal(topic, PREFIX & "/burst") then
		got_burst += 1
	end if
end for
test_equal("received binary msg", 1, got_bin)
test_equal("received empty msg", 1, got_empty)
test_equal("received full 500-msg burst", BURST_COUNT, got_burst)

-- 3) deliveryComplete tokens received
sequence dc = {}
for i = 1 to 2 do
	sequence dr = recv_timeout(g_dc_ch, 5)
	if dr[1] then
		dc = append(dc, dr[2])
	end if
end for
test_true("deliveryComplete saw t_bin", find(t_bin, dc) > 0)
test_true("deliveryComplete saw t_empty", find(t_empty, dc) > 0)

-- 4) MQTTClient_setCallbacksWithContext
atom ctx_ch = chan_create(16)
atom ctx_ptr = allocate_data(8)
poke_address(ctx_ptr, ctx_ch)
atom ctx_sub = MQTTClient_create(TCP_URI, PREFIX & "_ctx", MQTTCLIENT_PERSISTENCE_NONE)
test_equal("setCallbacksWithContext", MQTTCLIENT_SUCCESS,
	MQTTClient_setCallbacksWithContext(ctx_sub, ctx_ptr, routine_id("on_msg_ctx"), -1, -1))
test_equal("ctx connect", MQTTCLIENT_SUCCESS, MQTTClient_connect(ctx_sub))
test_equal("ctx subscribe", MQTTCLIENT_SUCCESS, MQTTClient_subscribe(ctx_sub, PREFIX & "/ctx_only", 1))
{} = MQTTClient_publish(pub, PREFIX & "/ctx_only", "ctx-payload", 1, 0)
sequence cr = recv_timeout(ctx_ch, 5)
test_equal("ctx callback fired", 1, cr[1])
if cr[1] then
	test_equal("ctx payload", "ctx-payload", cr[2][2][MA_PAYLOAD])
end if
{} = MQTTClient_disconnect(ctx_sub, 2)
MQTTClient_destroy(ctx_sub)
free(ctx_ptr)
chan_destroy(ctx_ch)

-- 5) connectionLost triggered by duplicate client_id
atom dup = MQTTClient_create(TCP_URI, PREFIX & "_sub", MQTTCLIENT_PERSISTENCE_NONE)
test_equal("dup connect kicks sub", MQTTCLIENT_SUCCESS, MQTTClient_connect(dup))
sequence cl = recv_timeout(g_cl_ch, 5)
test_equal("connectionLost fired", 1, cl[1])
{} = MQTTClient_disconnect(dup, 2)
MQTTClient_destroy(dup)

{} = MQTTClient_disconnect(pub, 2)
MQTTClient_destroy(pub)
{} = MQTTClient_disconnect(sub, 2)
MQTTClient_destroy(sub)
chan_destroy(g_msg_ch)
chan_destroy(g_dc_ch)
chan_destroy(g_cl_ch)

test_report()
