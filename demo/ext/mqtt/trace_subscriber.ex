include ext/mqtt/paho_mqtt.e
include std/text.e
include std/io.e

-- Open trace log file BEFORE registering the trace callback
integer trace_fn = open("trace.txt", "w")
if trace_fn = -1 then
	puts(2, "Error opening trace.txt for writing\n")
	abort(1)
end if

procedure trace_callback(atom level, sequence message)
	puts(trace_fn, sprint(level) & ": " & message & "\n")
	flush(trace_fn)
end procedure

MQTTClient_setTraceLevel(MQTTCLIENT_TRACE_MAXIMUM)
MQTTClient_setTraceCallback(routine_id("trace_callback"))

atom ret

MQTTClient_global_init()

-- Create client handle
atom client = MQTTClient_create("tcp://127.0.0.1:1883", "sub_trace_12345", MQTTCLIENT_PERSISTENCE_NONE)
if client <= 0 then
	puts(2, "Error creating client: " & MQTTClient_strerror(client) & "\n")
	MQTTClient_setTraceCallback(-1)
	close(trace_fn)
	abort(1)
end if

-- Configure connectOptions
sequence options = default_connectOptions
options[CO_USERNAME] = "my_user"
options[CO_PASSWORD] = "my_pass"

-- Connect
ret = MQTTClient_connect(client, options)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error connecting: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_destroy(client)
	MQTTClient_setTraceCallback(-1)
	close(trace_fn)
	abort(1)
end if

-- Subscribe
ret = MQTTClient_subscribe(client, "test", 2)
if ret != MQTTCLIENT_SUCCESS then
	puts(2, "Error subscribing: " & MQTTClient_strerror(ret) & "\n")
	MQTTClient_disconnect(client, 10)
	MQTTClient_destroy(client)
	MQTTClient_setTraceCallback(-1)
	close(trace_fn)
	abort(1)
end if

puts(1, "Listening for messages (trace logged to trace.txt; press 'x' to exit)...\n")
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

MQTTClient_unsubscribe(client, "test")
MQTTClient_disconnect(client, 10)
MQTTClient_destroy(client)

-- Unregister trace callback BEFORE closing the file handle
MQTTClient_setTraceCallback(-1)
close(trace_fn)
