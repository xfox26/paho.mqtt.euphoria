include ext/mqtt/paho_mqtt.e

atom ret

MQTTClient_global_init()

-- Create client handle for broker A
atom client_a = MQTTClient_create("tcp://127.0.0.1:1883", "pub_a_12345", MQTTCLIENT_PERSISTENCE_NONE)
if client_a <= 0 then
	puts(2, "Error creating client A: " & MQTTClient_strerror(client_a) & "\n")
	abort(1)
end if

-- Create client handle for broker B
atom client_b = MQTTClient_create("tcp://192.168.0.2:1883", "pub_b_12345", MQTTCLIENT_PERSISTENCE_NONE)
if client_b <= 0 then
	puts(2, "Error creating client B: " & MQTTClient_strerror(client_b) & "\n")
	MQTTClient_destroy(client_a)
	abort(1)
end if

-- Configure connectOptions for broker A
sequence options_a = default_connectOptions
options_a[CO_USERNAME] = "my_user"
options_a[CO_PASSWORD] = "my_pass"

-- Configure connectOptions for broker B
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

-- Publish to broker A
atom token_a = MQTTClient_publish(client_a, "test", "Test Message A", 2, 0)
if token_a < 0 then
	puts(2, "Error publishing to broker A: " & MQTTClient_strerror(token_a) & "\n")
elsif token_a > 0 then
	ret = MQTTClient_waitForCompletion(client_a, token_a, 10)
	if ret != MQTTCLIENT_SUCCESS then
		puts(2, "Error waiting on broker A: " & MQTTClient_strerror(ret) & "\n")
	end if
end if

-- Publish to broker B
atom token_b = MQTTClient_publish(client_b, "test", "Test Message B", 2, 0)
if token_b < 0 then
	puts(2, "Error publishing to broker B: " & MQTTClient_strerror(token_b) & "\n")
elsif token_b > 0 then
	ret = MQTTClient_waitForCompletion(client_b, token_b, 10)
	if ret != MQTTCLIENT_SUCCESS then
		puts(2, "Error waiting on broker B: " & MQTTClient_strerror(ret) & "\n")
	end if
end if

MQTTClient_disconnect(client_a, 10)
MQTTClient_disconnect(client_b, 10)
MQTTClient_destroy(client_a)
MQTTClient_destroy(client_b)
