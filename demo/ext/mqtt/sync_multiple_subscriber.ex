include ext/mqtt/paho_mqtt.e
include std/text.e

atom ret

MQTTClient_global_init()

-- Create client handle for broker A
atom client_a = MQTTClient_create("tcp://127.0.0.1:1883", "sub_a_12345", MQTTCLIENT_PERSISTENCE_NONE)
if client_a <= 0 then
	puts(2, "Error creating client A: " & MQTTClient_strerror(client_a) & "\n")
	abort(1)
end if

-- Create client handle for broker B
atom client_b = MQTTClient_create("tcp://192.168.0.2:1883", "sub_b_12345", MQTTCLIENT_PERSISTENCE_NONE)
if client_b <= 0 then
	puts(2, "Error creating client B: " & MQTTClient_strerror(client_b) & "\n")
	MQTTClient_destroy(client_a)
	abort(1)
end if

-- Configure connectOptions
sequence options_a = default_connectOptions
options_a[CO_USERNAME] = "my_user"
options_a[CO_PASSWORD] = "my_pass"

sequence options_b = default_connectOptions
options_b[CO_USERNAME] = "my_user"
options_b[CO_PASSWORD] = "my_pass"

-- Connect to broker A
ret = MQTTClient_connect(client_a, options_a)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error connecting to broker A: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_destroy(client_a)
	MQTTClient_destroy(client_b)
	abort(1)
end if

-- Connect to broker B
ret = MQTTClient_connect(client_b, options_b)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error connecting to broker B: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_disconnect(client_a, 10)
	MQTTClient_destroy(client_a)
	MQTTClient_destroy(client_b)
	abort(1)
end if

-- Subscribe on both brokers
ret = MQTTClient_subscribe(client_a, "test", 2)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error subscribing on broker A: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_disconnect(client_a, 10)
	MQTTClient_disconnect(client_b, 10)
	MQTTClient_destroy(client_a)
	MQTTClient_destroy(client_b)
	abort(1)
end if

ret = MQTTClient_subscribe(client_b, "test", 2)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error subscribing on broker B: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_unsubscribe(client_a, "test")
	MQTTClient_disconnect(client_a, 10)
	MQTTClient_disconnect(client_b, 10)
	MQTTClient_destroy(client_a)
	MQTTClient_destroy(client_b)
	abort(1)
end if

procedure print_message(sequence broker_name, sequence msg)
	puts(1, "Message from " & broker_name & "\n")
	puts(1, "  Topic   : " & msg[RE_TOPICNAME] & "\n")
	puts(1, "  Message : " & msg[RE_MESSAGE] & "\n")
	puts(1, "  QoS     : " & sprint(msg[RE_QOS]) & "\n")
	puts(1, "  Retained: " & sprint(msg[RE_RETAINED]) & "\n\n")
end procedure

-- Poll both brokers in a single-threaded loop using short timeouts (200 ms each)
puts(1, "Listening for messages from brokers A and B (press 'x' to exit)...\n")
while 1 do
	object msg_a = MQTTClient_receive(client_a, 0.2)
	if sequence(msg_a) then
		print_message("Broker A", msg_a)
	elsif msg_a < 0 then
		puts(2, "Broker A error: " & MQTTClient_strerror(msg_a) & "\n")
	end if

	object msg_b = MQTTClient_receive(client_b, 0.2)
	if sequence(msg_b) then
		print_message("Broker B", msg_b)
	elsif msg_b < 0 then
		puts(2, "Broker B error: " & MQTTClient_strerror(msg_b) & "\n")
	end if

	integer k = get_key()
	if k = 'x' or k = 'X' then
		puts(1, "Exiting...\n")
		exit
	end if
end while

MQTTClient_unsubscribe(client_a, "test")
MQTTClient_unsubscribe(client_b, "test")
MQTTClient_disconnect(client_a, 10)
MQTTClient_disconnect(client_b, 10)
MQTTClient_destroy(client_a)
MQTTClient_destroy(client_b)
