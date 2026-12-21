include ext/mqtt/paho_mqtt.e
include std/sequence.e
include std/text.e

atom ret

MQTTClient_global_init()

-- Create client handle
atom client = MQTTClient_create("tcp://127.0.0.1:1883", "sub_many_12345", MQTTCLIENT_PERSISTENCE_NONE)
if client <= 0 then
	puts(2, "Error creating client: " & MQTTClient_strerror(client) & "\n")
	abort(1)
end if

-- Configure connection options
sequence options = default_connectOptions
options[CO_USERNAME] = "my_user"
options[CO_PASSWORD] = "my_pass"

-- Connect
ret = MQTTClient_connect(client, options)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error connecting: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_destroy(client)
	abort(1)
end if

-- Subscribe to multiple topics, including single-level (+) and multi-level (#) wildcards
sequence subscriptions = {
	{"test", 2},
	{"sensors/+/temperature", 1},
	{"devices/#", 1},
	{"status/will", 2}
}

ret = MQTTClient_subscribeMany(client, subscriptions)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error subscribing: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_disconnect(client, 10)
	MQTTClient_destroy(client)
	abort(1)
end if

puts(1, "Listening on multiple topics & wildcards (press 'x' to exit)...\n")
while 1 do
	object received = MQTTClient_receive(client, 1)
	if sequence(received) then
		puts(1, "Topic   : " & received[RE_TOPICNAME] & "\n")
		puts(1, "Message : " & received[RE_MESSAGE] & "\n")
		puts(1, "QoS     : " & sprint(received[RE_QOS]) & "\n")
		puts(1, "Retained: " & sprint(received[RE_RETAINED]) & "\n\n")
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

-- Unsubscribe from all subscribed topics
MQTTClient_unsubscribeMany(client, vslice(subscriptions, 1))
MQTTClient_disconnect(client, 10)
MQTTClient_destroy(client)
