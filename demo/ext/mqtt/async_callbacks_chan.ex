-- Async callback demo using Layer 2 `MQTTClient_setCallbacksWithContext()`
-- and Threaded Euphoria channels (`std/thread.e`).
--
-- Usage:
--   eui demo/ext/mqtt/async_callbacks_chan.ex [tcp://127.0.0.1:1883] [topic]

include std/machine.e
include std/thread.e
include ext/mqtt/loader.e
include ext/mqtt/paho_mqtt.e

sequence cmd = command_line()
sequence BROKER = "tcp://127.0.0.1:1883"
sequence TOPIC = "demo/async/events"
if length(cmd) >= 3 then BROKER = cmd[3] end if
if length(cmd) >= 4 then TOPIC = cmd[4] end if

constant g_msg_ch = chan_create(64)
constant g_evt_ch = chan_create(32)

-- C-heap context shared safely with Paho's foreign callback thread.
constant g_ctx = allocate_data(16)
poke_address(g_ctx, g_msg_ch)
poke_address(g_ctx + ADDRESS_LENGTH, g_evt_ch)

function on_message(atom ctx, sequence topic, sequence message)
	atom msg_ch = peek_address(ctx)
	{} = chan_send(msg_ch, {topic, message[MA_PAYLOAD], message[MA_QOS]})
	return 1
end function

procedure on_delivery(atom ctx, integer token)
	atom evt_ch = peek_address(ctx + ADDRESS_LENGTH)
	{} = chan_try_send(evt_ch, {"delivery", token})
end procedure

procedure on_lost(atom ctx, sequence cause)
	atom evt_ch = peek_address(ctx + ADDRESS_LENGTH)
	{} = chan_try_send(evt_ch, {"lost", cause})
end procedure

atom client = MQTTClient_create(BROKER, "demo_async_chan", MQTTCLIENT_PERSISTENCE_NONE)
if client <= 0 then
	printf(2, "Create failed: %s\n", {MQTTClient_strerror(client)})
	abort(1)
end if

atom rc = MQTTClient_setCallbacksWithContext(
	client,
	g_ctx,
	routine_id("on_message"),
	routine_id("on_delivery"),
	routine_id("on_lost")
)
if rc != MQTTCLIENT_SUCCESS then
	printf(2, "setCallbacks failed: %s\n", {MQTTClient_strerror(rc)})
	MQTTClient_destroy(client)
	abort(1)
end if

rc = MQTTClient_connect(client)
if rc != MQTTCLIENT_SUCCESS then
	printf(2, "Connect failed: %s\n", {MQTTClient_strerror(rc)})
	MQTTClient_destroy(client)
	abort(1)
end if

{} = MQTTClient_subscribe(client, TOPIC, 1)
for i = 1 to 3 do
	atom tok = MQTTClient_publish(client, TOPIC, sprintf("async-msg-%d", {i}), 1, 0)
	printf(1, "Published token %d\n", {tok})
end for

integer received = 0
integer delivered = 0
while received < 3 or delivered < 3 do
	sequence sel = chan_select({
		{SELECT_RECV, g_msg_ch},
		{SELECT_RECV, g_evt_ch}
	}, 5)
	if sel[1] = SELECT_RECV and sel[2] = 1 then
		received += 1
		printf(1, "RECV [%s] (QoS %d): %s\n", {sel[3][1], sel[3][3], sel[3][2]})
	elsif sel[1] = SELECT_RECV and sel[2] = 2 then
		if equal(sel[3][1], "delivery") then
			delivered += 1
			printf(1, "DELIVERED token %d\n", {sel[3][2]})
		else
			printf(1, "CONNECTION LOST: %s\n", {sel[3][2]})
			exit
		end if
	else
		puts(1, "Timed out waiting for async messages.\n")
		exit
	end if
end while

{} = MQTTClient_disconnect(client, 2)
MQTTClient_destroy(client)
free(g_ctx)
chan_destroy(g_msg_ch)
chan_destroy(g_evt_ch)
