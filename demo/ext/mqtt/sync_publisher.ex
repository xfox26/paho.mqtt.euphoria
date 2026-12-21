include ext/mqtt/paho_mqtt.e

atom ret

MQTTClient_global_init()

-- Create client handle (in-memory persistence, default NULL context)
atom client = MQTTClient_create("tcp://127.0.0.1:1883", "pub12345", MQTTCLIENT_PERSISTENCE_NONE)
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

-- 1. Publish with QoS 0 (fire-and-forget; token is 0 on success)
atom token = MQTTClient_publish(client, "sensors/temperature", "23.5", 0, 0)
if token < 0 then
	puts(2, "Error publishing QoS 0: " & MQTTClient_strerror(token) & "\n")
else
	puts(1, "Published QoS 0 message\n")
end if

-- 2. Publish with QoS 2 (exactly once) and wait for completion
token = MQTTClient_publish(client, "test", "Test Message", 2, 0)
if token < 0 then
	puts(2, "Error publishing QoS 2: " & MQTTClient_strerror(token) & "\n")
	MQTTClient_disconnect(client, 10)
	MQTTClient_destroy(client)
	abort(1)
elsif token > 0 then
	ret = MQTTClient_waitForCompletion(client, token, 10)
	if ret != MQTTCLIENT_SUCCESS then
		puts(2, "Error waiting for completion: " & MQTTClient_strerror(ret) & "\n")
	else
		printf(1, "Published QoS 2 message (token=%d)\n", {token})
	end if
end if

-- 3. Publish a retained message (stored on broker for future subscribers)
token = MQTTClient_publish(client, "device/pub12345/info", "firmware=1.0.0", 1, 1)
if token > 0 then
	ret = MQTTClient_waitForCompletion(client, token, 10)
	if ret = MQTTCLIENT_SUCCESS then
		puts(1, "Published retained message\n")
	end if
end if

-- To clear a retained message, publish an empty payload "" with retained = 1:
-- token = MQTTClient_publish(client, "device/pub12345/info", "", 1, 1)

MQTTClient_disconnect(client, 10)
MQTTClient_destroy(client)
