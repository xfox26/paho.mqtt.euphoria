-- Layer 1 demo: multiplexing two MQTT connections with `chan_select()`
-- without polling loops.
--
-- Usage:
--   eui demo/ext/mqtt/threaded_multi_broker_select.ex [tcp://127.0.0.1:1883]

include std/thread.e
include ext/mqtt/mqtt.e

sequence cmd = command_line()
sequence BROKER = "tcp://127.0.0.1:1883"
if length(cmd) >= 3 then BROKER = cmd[3] end if

object a = mqtt_open(BROKER, "demo_sel_alpha")
object b = mqtt_open(BROKER, "demo_sel_beta")
if atom(a) or atom(b) then
	puts(2, "Failed to open MQTT connections.\n")
	if sequence(a) then mqtt_close(a) end if
	if sequence(b) then mqtt_close(b) end if
	abort(1)
end if

{} = mqtt_sub(a, "demo/select/alpha", 1)
{} = mqtt_sub(b, "demo/select/beta", 1)

atom rc_a = mqtt_pub(a, "demo/select/alpha", "ping-from-alpha", 1)
atom rc_b = mqtt_pub(b, "demo/select/beta", "ping-from-beta", 1)
if rc_a < 0 or rc_b < 0 then
	puts(2, "Publish failed.\n")
end if

integer done = 0
while done < 2 do
	sequence sel = chan_select({
		{SELECT_RECV, mqtt_msg_chan(a)},
		{SELECT_RECV, mqtt_msg_chan(b)}
	}, 5)
	if sel[1] = SELECT_RECV then
		sequence msg = sel[3]
		if sel[2] = 1 then
			printf(1, "[broker A] %s => %s\n", {msg[RE_TOPICNAME], msg[RE_MESSAGE]})
		else
			printf(1, "[broker B] %s => %s\n", {msg[RE_TOPICNAME], msg[RE_MESSAGE]})
		end if
		done += 1
	else
		puts(1, "Timed out waiting for messages.\n")
		exit
	end if
end while

mqtt_close(a)
mqtt_close(b)
