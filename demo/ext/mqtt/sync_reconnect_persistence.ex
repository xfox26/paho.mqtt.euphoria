include ext/mqtt/paho_mqtt.e
include std/os.e

-- Real-world resilient MQTT client:
--   - Disk persistence (MQTTCLIENT_PERSISTENCE_DEFAULT) with a custom directory path
--   - Persistent session (CO_CLEANSESSION = 0) so the broker queues QoS 1/2 messages while offline
--   - Failover broker list (CO_SERVERURIS)
--   - Automatic reconnection loop when disconnected
--   - Periodic telemetry publishing + checking pending delivery tokens + MQTTClient_yield()

constant CLIENT_ID = "iot_gateway_01"
constant PERSIST_DIR = "./mqtt_persistence"
constant TELEMETRY_TOPIC = "gateway/01/telemetry"
constant CONTROL_TOPIC = "gateway/01/control"

MQTTClient_global_init()

-- Create client with filesystem persistence stored in PERSIST_DIR
atom client = MQTTClient_create(
	"tcp://127.0.0.1:1883",
	CLIENT_ID,
	MQTTCLIENT_PERSISTENCE_DEFAULT,
	PERSIST_DIR
)
if client <= 0 then
	puts(2, "Error creating client: " & MQTTClient_strerror(client) & "\n")
	abort(1)
end if

-- Persistent session + failover URIs
sequence options = default_connectOptions
options[CO_CLEANSESSION] = 0
options[CO_KEEPALIVEINTERVAL] = 15
options[CO_CONNECTTIMEOUT] = 10
options[CO_USERNAME] = "my_user"
options[CO_PASSWORD] = "my_pass"
options[CO_SERVERURIS] = {"tcp://127.0.0.1:1883", "tcp://127.0.0.1:1884"}

function ensure_connected(atom hndl, sequence opts)
	if MQTTClient_isConnected(hndl) then
		return 1
	end if

	puts(1, "Connecting to broker...\n")
	atom rc = MQTTClient_connect(hndl, opts)
	if rc != MQTTCLIENT_SUCCESS then
		puts(2, "Connect failed: " & MQTTClient_strerror(rc) & "\n")
		return 0
	end if

	puts(1, "Connected!\n")
	rc = MQTTClient_subscribe(hndl, CONTROL_TOPIC, 1)
	if rc != MQTTCLIENT_SUCCESS then
		puts(2, "Subscribe failed: " & MQTTClient_strerror(rc) & "\n")
		return 0
	end if
	return 1
end function

atom last_publish = 0
integer seq_num = 0

puts(1, "Starting resilient client (press 'x' to exit)...\n")
while 1 do
	if not ensure_connected(client, options) then
		puts(1, "Retrying in 3 seconds...\n")
		sleep(3)
	else
		-- Receive incoming control messages (1 second timeout also services keep-alive)
		object received = MQTTClient_receive(client, 1)
		if sequence(received) then
			printf(1, "Control [%s] (dup=%d): %s\n", {
				received[RE_TOPICNAME],
				received[RE_DUP],
				received[RE_MESSAGE]
			})
		elsif received < 0 and received != MQTTCLIENT_RECEIVE_TIMEOUT then
			puts(2, "Receive error: " & MQTTClient_strerror(received) & "\n")
		end if

		-- Publish telemetry every 5 seconds
		if MQTTClient_isConnected(client) and (time() - last_publish) >= 5 then
			seq_num += 1
			sequence payload = sprintf("{\"seq\":%d,\"status\":\"ok\"}", {seq_num})
			atom token = MQTTClient_publish(client, TELEMETRY_TOPIC, payload, 1, 0)
			if token < 0 then
				puts(2, "Publish error: " & MQTTClient_strerror(token) & "\n")
			else
				printf(1, "Sent telemetry #%d (token=%d)\n", {seq_num, token})
				last_publish = time()
			end if
		end if

		-- Service protocol state and inspect any in-flight deliveries
		MQTTClient_yield()
		object pending = MQTTClient_getPendingDeliveryTokens(client)
		if sequence(pending) and length(pending) > 0 then
			printf(1, "Pending delivery tokens: %d\n", {length(pending)})
		end if
	end if

	integer k = get_key()
	if k = 'x' or k = 'X' then
		puts(1, "Exiting...\n")
		exit
	end if
end while

if MQTTClient_isConnected(client) then
	MQTTClient_disconnect(client, 10)
end if
MQTTClient_destroy(client)
