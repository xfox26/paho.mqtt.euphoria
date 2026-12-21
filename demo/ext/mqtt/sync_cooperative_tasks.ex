include ext/mqtt/paho_mqtt.e

-- Thread-safe concurrency in OpenEuphoria using built-in cooperative multitasking
-- (task_create / task_schedule / task_yield).
--
-- All tasks execute on the single main OS thread, so sharing sequences, I/O,
-- and MQTT client handles across tasks is 100% safe without OS-thread races.

constant SUB_TOPIC = "chat/room1"
constant PUB_TOPIC = "chat/room1"

atom client = 0
integer running = 1
integer msg_count = 0

-- Task 1: Poll incoming messages with a short timeout and yield cooperatively
procedure subscriber_task()
	while running do
		object received = MQTTClient_receive(client, 0.05) -- 50 ms
		if sequence(received) then
			printf(1, "[RECV] %s -> %s (qos=%d)\n", {
				received[RE_TOPICNAME],
				received[RE_MESSAGE],
				received[RE_QOS]
			})
		elsif received < 0 then
			puts(2, "[RECV] Error: " & MQTTClient_strerror(received) & "\n")
			if received = MQTTCLIENT_DISCONNECTED then
				running = 0
			end if
		end if
		task_yield()
	end while
end procedure

-- Task 2: Periodically publish heartbeat messages while the subscriber keeps listening
procedure publisher_task()
	while running do
		msg_count += 1
		sequence payload = sprintf("heartbeat #%d", {msg_count})
		atom token = MQTTClient_publish(client, PUB_TOPIC, payload, 1, 0)
		if token < 0 then
			puts(2, "[PUB ] Error: " & MQTTClient_strerror(token) & "\n")
		elsif token > 0 then
			atom rc = MQTTClient_waitForCompletion(client, token, 5)
			if rc = MQTTCLIENT_SUCCESS then
				puts(1, "[PUB ] Sent: " & payload & "\n")
			else
				puts(2, "[PUB ] Delivery failed: " & MQTTClient_strerror(rc) & "\n")
			end if
		end if
		task_yield()
	end while
end procedure

-- Main setup
MQTTClient_global_init()

client = MQTTClient_create("tcp://127.0.0.1:1883", "coop_client_01", MQTTCLIENT_PERSISTENCE_NONE)
if client <= 0 then
	puts(2, "Error creating client: " & MQTTClient_strerror(client) & "\n")
	abort(1)
end if

sequence options = default_connectOptions
options[CO_USERNAME] = "my_user"
options[CO_PASSWORD] = "my_pass"
options[CO_KEEPALIVEINTERVAL] = 20

atom ret = MQTTClient_connect(client, options)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error connecting: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_destroy(client)
	abort(1)
end if

ret = MQTTClient_subscribe(client, SUB_TOPIC, 1)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error subscribing: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_disconnect(client, 10)
	MQTTClient_destroy(client)
	abort(1)
end if

-- Schedule cooperative tasks
atom tid_sub = task_create(routine_id("subscriber_task"), {})
atom tid_pub = task_create(routine_id("publisher_task"), {})

task_schedule(tid_sub, {0.05, 0.1}) -- poll frequently
task_schedule(tid_pub, {3, 3})      -- publish every 3 seconds

puts(1, "Cooperative tasks running (press 'x' to exit)...\n")
while running do
	integer k = get_key()
	if k = 'x' or k = 'X' then
		puts(1, "Exiting...\n")
		running = 0
	end if
	task_yield()
end while

-- Give cooperative tasks one turn to exit cleanly
task_yield()

MQTTClient_unsubscribe(client, SUB_TOPIC)
MQTTClient_disconnect(client, 10)
MQTTClient_destroy(client)
