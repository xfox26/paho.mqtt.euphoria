include ext/mqtt/paho_mqtt.e

-- Real-world IoT presence pattern using Last Will and Testament (LWT) + retained status:
--   1. Register an LWT message ("offline", retained=1) on "devices/sensor01/status".
--   2. After connecting, publish "online" (retained=1) to the same topic.
--   3. If the client crashes or loses network abruptly, the broker automatically
--      publishes the LWT ("offline") to all subscribers.
--   4. On graceful shutdown, publish "offline" explicitly before disconnecting
--      (brokers do NOT publish the LWT after a clean DISCONNECT packet).

constant STATUS_TOPIC = "devices/sensor01/status"
constant COMMAND_TOPIC = "devices/sensor01/cmd"

atom ret

MQTTClient_global_init()

atom client = MQTTClient_create("tcp://127.0.0.1:1883", "sensor01", MQTTCLIENT_PERSISTENCE_NONE)
if client <= 0 then
	puts(2, "Error creating client: " & MQTTClient_strerror(client) & "\n")
	abort(1)
end if

-- Configure connectOptions with Last Will and Testament (LWT)
sequence options = default_connectOptions
options[CO_USERNAME] = "my_user"
options[CO_PASSWORD] = "my_pass"
options[CO_KEEPALIVEINTERVAL] = 15

options[CO_WILL] = default_willOptions
options[CO_WILL][WL_TOPIC] = STATUS_TOPIC
options[CO_WILL][WL_MESSAGE] = "offline"
options[CO_WILL][WL_RETAINED] = 1
options[CO_WILL][WL_QOS] = 1

-- Connect
ret = MQTTClient_connect(client, options)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error connecting: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_destroy(client)
	abort(1)
end if

-- Announce device is online (retained)
atom token = MQTTClient_publish(client, STATUS_TOPIC, "online", 1, 1)
if token > 0 then
	MQTTClient_waitForCompletion(client, token, 10)
end if

-- Subscribe to command topic
ret = MQTTClient_subscribe(client, COMMAND_TOPIC, 1)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error subscribing: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_disconnect(client, 10)
	MQTTClient_destroy(client)
	abort(1)
end if

puts(1, "Device online (LWT configured on '" & STATUS_TOPIC & "').\n")
puts(1, "Listening for commands on '" & COMMAND_TOPIC & "' (press 'x' for graceful exit, Ctrl+C to test LWT)...\n")

while 1 do
	object received = MQTTClient_receive(client, 1)
	if sequence(received) then
		puts(1, "Command received [" & received[RE_TOPICNAME] & "]: " & received[RE_MESSAGE] & "\n")
	elsif received < 0 then
		puts(2, "Error receiving: " & MQTTClient_strerror(received) & "\n")
		if received = MQTTCLIENT_DISCONNECTED then
			exit
		end if
	end if

	integer k = get_key()
	if k = 'x' or k = 'X' then
		puts(1, "Graceful shutdown...\n")
		exit
	end if
end while

-- Publish explicit offline status on graceful shutdown
if MQTTClient_isConnected(client) then
	token = MQTTClient_publish(client, STATUS_TOPIC, "offline", 1, 1)
	if token > 0 then
		MQTTClient_waitForCompletion(client, token, 10)
	end if
	MQTTClient_unsubscribe(client, COMMAND_TOPIC)
	MQTTClient_disconnect(client, 10)
end if

MQTTClient_destroy(client)
