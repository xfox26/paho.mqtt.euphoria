include ext/mqtt/paho_mqtt.e
include std/text.e

atom ret

MQTTClient_global_init()

-- Create client handle
atom client = MQTTClient_create("tcp://127.0.0.1:1883", "sub12345", MQTTCLIENT_PERSISTENCE_NONE)
if client <= 0 then
	puts(2, "Error creating client: " & MQTTClient_strerror(client) & "\n")
	abort(1)
end if

-- Configure connection options
sequence options = default_connectOptions
options[CO_USERNAME] = "my_user"
options[CO_PASSWORD] = "my_pass"
options[CO_KEEPALIVEINTERVAL] = 20

-- Connect to broker
ret = MQTTClient_connect(client, options)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error connecting: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_destroy(client)
	abort(1)
end if

-- Subscribe
ret = MQTTClient_subscribe(client, "test", 2)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error subscribing: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_disconnect(client, 10)
	MQTTClient_destroy(client)
	abort(1)
end if

puts(1, "Listening for messages on 'test' (press 'x' to exit)...\n")
while 1 do
	object received = MQTTClient_receive(client, 1)
	if sequence(received) then
		puts(1, "Topic   : " & received[RE_TOPICNAME] & "\n")
		puts(1, "Message : " & received[RE_MESSAGE] & "\n")
		puts(1, "QoS     : " & sprint(received[RE_QOS]) & "\n")
		puts(1, "Retained: " & sprint(received[RE_RETAINED]) & "\n")
		puts(1, "Dup     : " & sprint(received[RE_DUP]) & "\n")
		puts(1, "MsgID   : " & sprint(received[RE_MSGID]) & "\n\n")
	elsif received = MQTTCLIENT_RECEIVE_TIMEOUT then
		-- No message received within the timeout window
	elsif received < 0 then
		puts(2, "Error receiving: " & MQTTClient_strerror(received) & "\n")
		if received = MQTTCLIENT_DISCONNECTED then
			exit
		end if
	end if

	integer k = get_key()
	if k = 'x' or k = 'X' then
		puts(1, "Exiting...\n")
		exit
	end if
end while

MQTTClient_unsubscribe(client, "test")
MQTTClient_disconnect(client, 10)
MQTTClient_destroy(client)
