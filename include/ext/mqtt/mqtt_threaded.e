-- Layer 1 ("Euphoria style") thread-safe MQTT client built on top of
-- Eclipse Paho MQTT C (`paho-mqtt3cs`) and Threaded Euphoria channels.
--
-- Quick start:
--   include ext/mqtt/mqtt.e
--
--   object c = mqtt_open("tcp://127.0.0.1:1883", "sensor_01")
--   if sequence(c) then
--       {} = mqtt_sub(c, "sensors/#", 1)
--       {} = mqtt_pub(c, "sensors/temp", "23.5", 1)
--       object msg = mqtt_recv(c, 5000)
--       if sequence(msg) then
--           printf(1, "[%s] %s\n", {msg[RE_TOPICNAME], msg[RE_MESSAGE]})
--       end if
--       mqtt_close(c)
--   end if
--
-- Thread-safety notes:
-- - Incoming messages and broker events arrive on Paho's internal C thread
--   (auto-attached by Threaded Euphoria) and are forwarded directly into
--   `std/thread.e` channels using a C-heap context block.
-- - Use `mqtt_msg_chan(c)` and `mqtt_event_chan(c)` directly inside
--   `chan_select()` alongside timers, other brokers, or `eu-lvgl` UI channels.
-- - `mqtt_close(c)` follows `[RISK-020]` safe shutdown ordering:
--   set `closing_flag` -> close channels (unblocking any waiting sender) ->
--   `MQTTClient_disconnect()` -> `MQTTClient_destroy()` -> drain/destroy
--   channels and free C-heap context.

namespace mqtt_threaded

include std/dll.e
include std/machine.e
include std/text.e
include std/thread.e
include ext/mqtt/loader.e
include ext/mqtt/paho_mqtt.e

--**
-- Client handle field indices returned by `mqtt_open()`.
public enum
	-- Paho `MQTTClient` handle (`atom`).
	MQ_HANDLE,
	-- Channel receiving message tuples `{topic, payload, qos, retained, dup, msgid}`.
	MQ_MSG_CHAN,
	-- Channel receiving event tuples `{"delivery", token}` or `{"lost", cause}`.
	MQ_EVENT_CHAN,
	-- Shared atomic flag set to `1` at the start of `mqtt_close()` (`[RISK-020]`).
	MQ_CLOSING_FLAG,
	-- C-heap callback context pointer freed on `mqtt_close()`.
	MQ_CTX_PTR,
	-- Optional external fan-in channel supplied via `"out_chan"` (`0` if unused).
	MQ_EXT_CHAN,
	-- Client ID string copied for tagged fan-in events.
	MQ_CLIENT_ID

--**
-- Event tuple field indices delivered on `mqtt_event_chan(c)`.
public enum
	-- Event kind string: `"delivery"` or `"lost"`.
	MQ_EVT_KIND,
	-- Event value: delivery token (`integer`) or disconnect cause (`sequence`).
	MQ_EVT_DATA

--**
-- Tagged message tuple indices forwarded to an external `"out_chan"` bridge.
public enum
	-- Client ID string of the receiving connection.
	MQM_CLIENT_ID,
	-- Topic string.
	MQM_TOPIC,
	-- Payload byte sequence / string.
	MQM_PAYLOAD,
	-- MQTT QoS level (`0`, `1`, or `2`).
	MQM_QOS,
	-- Retained flag (`0` or `1`).
	MQM_RETAINED,
	-- Duplicate delivery flag (`0` or `1`).
	MQM_DUP,
	-- MQTT message ID (`integer`).
	MQM_MSGID

-- C-heap context block offsets (read directly by Paho's foreign C thread).
ifdef BITS64 then
	constant CTX_PTR_BYTES = 8
elsedef
	constant CTX_PTR_BYTES = 4
end ifdef

constant
	CTX_OFF_MSG_CHAN   = 0,
	CTX_OFF_EVENT_CHAN = CTX_PTR_BYTES,
	CTX_OFF_CLOSING    = CTX_PTR_BYTES * 2,
	CTX_OFF_EXT_CHAN   = CTX_PTR_BYTES * 3,
	CTX_OFF_CLIENT_PTR = CTX_PTR_BYTES * 4,
	CTX_SIZE           = CTX_PTR_BYTES * 5

-- Foreign-thread callback: forwards arrived message to channels.
function threaded_on_message(atom ctx_ptr, sequence topic, sequence message)
	if ctx_ptr = NULL then
		return 1
	end if
	atom closing_flag = peek_address(ctx_ptr + CTX_OFF_CLOSING)
	if closing_flag != 0 and shared_get(closing_flag) != 0 then
		return 1
	end if

	atom msg_chan = peek_address(ctx_ptr + CTX_OFF_MSG_CHAN)
	atom ext_chan = peek_address(ctx_ptr + CTX_OFF_EXT_CHAN)

	sequence item = {
		topic,
		message[MA_PAYLOAD],
		message[MA_QOS],
		message[MA_RETAINED],
		message[MA_DUP],
		message[MA_MSGID]
	}

	if msg_chan != 0 then
		{} = chan_send(msg_chan, item)
	end if

	if ext_chan != 0 then
		atom id_ptr = peek_address(ctx_ptr + CTX_OFF_CLIENT_PTR)
		sequence cid = ""
		if id_ptr != NULL then
			cid = peek_string(id_ptr)
		end if
		sequence tagged = {
			cid,
			item[1],
			item[2],
			item[3],
			item[4],
			item[5],
			item[6]
		}
		{} = chan_try_send(ext_chan, tagged)
	end if

	return 1
end function

-- Foreign-thread callback: forwards delivery token to event_chan (non-blocking).
procedure threaded_on_delivery(atom ctx_ptr, integer token)
	if ctx_ptr = NULL then
		return
	end if
	atom closing_flag = peek_address(ctx_ptr + CTX_OFF_CLOSING)
	if closing_flag != 0 and shared_get(closing_flag) != 0 then
		return
	end if

	atom event_chan = peek_address(ctx_ptr + CTX_OFF_EVENT_CHAN)
	if event_chan != 0 then
		{} = chan_try_send(event_chan, {"delivery", token})
	end if
end procedure

-- Foreign-thread callback: forwards disconnect cause to event_chan (non-blocking).
procedure threaded_on_lost(atom ctx_ptr, sequence cause)
	if ctx_ptr = NULL then
		return
	end if
	atom closing_flag = peek_address(ctx_ptr + CTX_OFF_CLOSING)
	if closing_flag != 0 and shared_get(closing_flag) != 0 then
		return
	end if

	atom event_chan = peek_address(ctx_ptr + CTX_OFF_EVENT_CHAN)
	if event_chan != 0 then
		{} = chan_try_send(event_chan, {"lost", cause})
	end if
end procedure

function uri_needs_ssl(sequence uri)
	sequence low = lower(uri)
	if length(low) >= 6 and equal(low[1..6], "ssl://") then
		return 1
	end if
	if length(low) >= 6 and equal(low[1..6], "wss://") then
		return 1
	end if
	if length(low) >= 7 and equal(low[1..7], "mqtts://") then
		return 1
	end if
	return 0
end function

--**
-- Open a thread-safe, callback-driven MQTT client connection backed by
-- `std/thread.e` channels.
--
-- Parameters:
-- - `server_uri`: broker URI (`tcp://host:1883`, `ssl://host:8883`, `ws://...`, `wss://...`).
-- - `client_id`: unique MQTT client identifier string.
-- - `opts`: optional sequence of `{key, value}` pairs:
--   - `"username"` (`sequence`): broker username.
--   - `"password"` (`sequence`): broker password.
--   - `"keepalive"` (`integer`): keep-alive interval in seconds (default `60`).
--   - `"cleansession"` (`integer`): clean session flag (default `1`).
--   - `"connect_timeout"` (`integer`): connect timeout in seconds (default `30`).
--   - `"retry_interval"` (`integer`): retry interval in seconds (default `0`).
--   - `"mqtt_version"` (`integer`): `MQTTVERSION_*` constant.
--   - `"will"` (`sequence`): LWT `{topic, message, retained, qos}`.
--   - `"ssl"` (`sequence`): full `MQTTClient_SSLOptions` sequence.
--   - `"trust_store"` (`sequence`): PEM CA file path (auto-falls back to `cacert.pem` for TLS URIs).
--   - `"verify_cert"` (`integer`): `SO_ENABLESERVERCERTAUTH` (`0` or `1`, default `1`).
--   - `"verify_host"` (`integer`): `SO_VERIFY` hostname check (`0` or `1`, default `0`).
--   - `"server_uris"` (`sequence`): list of failover broker URIs.
--   - `"persistence"` (`integer`): `MQTTCLIENT_PERSISTENCE_*` (default `MQTTCLIENT_PERSISTENCE_NONE`).
--   - `"persistence_dir"` (`object`): directory path string or `NULL`.
--   - `"chan_cap"` (`integer`): capacity of message channel (default `256`).
--   - `"event_cap"` (`integer`): capacity of event channel (default `64`).
--   - `"out_chan"` (`atom`): optional external channel receiving `{client_id, topic, payload, qos, retained, dup, msgid}`.
--
-- Returns:
-- A client handle sequence on success, or a negative `MQTTCLIENT_*` error code (`atom`).
--
-- Note:
-- Because Paho C starts its process-global background thread when callbacks
-- are active, do not call synchronous `MQTTClient_receive()` in the same
-- process as `mqtt_open()`.
public function mqtt_open(sequence server_uri, sequence client_id, sequence opts = {})
	integer persistence_type = MQTTCLIENT_PERSISTENCE_NONE
	object persistence_dir = NULL
	integer chan_cap = 256
	integer event_cap = 64
	atom ext_chan = 0
	sequence conn_opts = default_connectOptions
	integer use_custom_ssl = uri_needs_ssl(server_uri)
	sequence ssl_opts = default_sslOptions

	for i = 1 to length(opts) do
		if sequence(opts[i]) and length(opts[i]) = 2 then
			sequence key = lower(opts[i][1])
			object val = opts[i][2]
			switch key do
				case "username" then
					conn_opts[CO_USERNAME] = val
				case "password" then
					conn_opts[CO_PASSWORD] = val
				case "keepalive" then
					conn_opts[CO_KEEPALIVEINTERVAL] = val
				case "cleansession" then
					conn_opts[CO_CLEANSESSION] = val
				case "connect_timeout" then
					conn_opts[CO_CONNECTTIMEOUT] = val
				case "retry_interval" then
					conn_opts[CO_RETRYINTERVAL] = val
				case "mqtt_version" then
					conn_opts[CO_MQTTVERSION] = val
				case "will" then
					conn_opts[CO_WILL] = val
				case "server_uris" then
					conn_opts[CO_SERVERURIS] = val
				case "ssl" then
					if sequence(val) then
						ssl_opts = val
						use_custom_ssl = 1
					end if
				case "trust_store" then
					ssl_opts[SO_TRUSTSTORE] = val
					use_custom_ssl = 1
				case "verify_cert" then
					ssl_opts[SO_ENABLESERVERCERTAUTH] = val
					use_custom_ssl = 1
				case "verify_host" then
					ssl_opts[SO_VERIFY] = val
					use_custom_ssl = 1
				case "persistence" then
					persistence_type = val
				case "persistence_dir" then
					persistence_dir = val
				case "chan_cap" then
					if atom(val) and val >= 0 then
						chan_cap = val
					end if
				case "event_cap" then
					if atom(val) and val >= 0 then
						event_cap = val
					end if
				case "out_chan" then
					if atom(val) then
						ext_chan = val
					end if
			end switch
		end if
	end for

	if use_custom_ssl then
		conn_opts[CO_SSL] = ssl_opts
	end if

	atom hndl = MQTTClient_create(server_uri, client_id, persistence_type, persistence_dir)
	if hndl <= 0 then
		return hndl
	end if

	atom msg_chan = chan_create(chan_cap)
	atom event_chan = chan_create(event_cap)
	atom closing_flag = shared_create(0)
	atom cid_ptr = allocate_string(client_id)

	atom ctx_ptr = allocate_data(CTX_SIZE)
	mem_set(ctx_ptr, 0, CTX_SIZE)
	poke_address(ctx_ptr + CTX_OFF_MSG_CHAN, msg_chan)
	poke_address(ctx_ptr + CTX_OFF_EVENT_CHAN, event_chan)
	poke_address(ctx_ptr + CTX_OFF_CLOSING, closing_flag)
	poke_address(ctx_ptr + CTX_OFF_EXT_CHAN, ext_chan)
	poke_address(ctx_ptr + CTX_OFF_CLIENT_PTR, cid_ptr)

	atom ret = MQTTClient_setCallbacksWithContext(
		hndl,
		ctx_ptr,
		routine_id("threaded_on_message"),
		routine_id("threaded_on_delivery"),
		routine_id("threaded_on_lost")
	)
	if ret != MQTTCLIENT_SUCCESS then
		MQTTClient_destroy(hndl)
		chan_destroy(msg_chan)
		chan_destroy(event_chan)
		shared_destroy(closing_flag)
		free(cid_ptr)
		free(ctx_ptr)
		return ret
	end if

	ret = MQTTClient_connect(hndl, conn_opts)
	if ret != MQTTCLIENT_SUCCESS then
		shared_set(closing_flag, 1)
		chan_close(msg_chan)
		chan_close(event_chan)
		MQTTClient_destroy(hndl)
		chan_destroy(msg_chan)
		chan_destroy(event_chan)
		shared_destroy(closing_flag)
		free(cid_ptr)
		free(ctx_ptr)
		return ret
	end if

	return {hndl, msg_chan, event_chan, closing_flag, ctx_ptr, ext_chan, client_id}
end function

--**
-- Return the message channel (`atom`) for direct use with `chan_select()`.
public function mqtt_msg_chan(sequence c)
	return c[MQ_MSG_CHAN]
end function

--**
-- Return the event channel (`atom`) delivering `{"delivery", token}` and
-- `{"lost", cause}` events for direct use with `chan_select()`.
public function mqtt_event_chan(sequence c)
	return c[MQ_EVENT_CHAN]
end function

--**
-- Subscribe to a topic filter (supports `+` and `#` wildcards).
public function mqtt_sub(sequence c, sequence topic, integer qos = 0)
	return MQTTClient_subscribe(c[MQ_HANDLE], topic, qos)
end function

--**
-- Unsubscribe from a topic filter.
public function mqtt_unsub(sequence c, sequence topic)
	return MQTTClient_unsubscribe(c[MQ_HANDLE], topic)
end function

--**
-- Publish a text or binary payload to `topic`.
--
-- Returns:
-- `0` for QoS 0 success, a positive delivery token for QoS 1/2, or a negative
-- `MQTTCLIENT_*` error code.
public function mqtt_pub(sequence c, sequence topic, sequence payload, integer qos = 0, integer retain = 0)
	return MQTTClient_publish(c[MQ_HANDLE], topic, payload, qos, retain)
end function

--**
-- Wait up to `timeout_sec` seconds for a QoS 1/2 delivery token to complete.
public function mqtt_wait(sequence c, atom token, atom timeout_sec = 5)
	if token <= 0 then
		return MQTTCLIENT_SUCCESS
	end if
	return MQTTClient_waitForCompletion(c[MQ_HANDLE], token, timeout_sec)
end function

--**
-- Return `1` if the underlying client is currently connected, `0` otherwise.
public function mqtt_is_connected(sequence c)
	return MQTTClient_isConnected(c[MQ_HANDLE])
end function

--**
-- Receive the next incoming message from the client's channel.
--
-- Parameters:
-- - `c`: client handle returned by `mqtt_open()`.
-- - `timeout_ms`: wait timeout in milliseconds:
--   - `< 0` (default): block until a message arrives or the client closes.
--   - `= 0`: non-blocking poll.
--   - `> 0`: wait up to `timeout_ms` milliseconds.
--
-- Returns:
-- - `{topic, payload, qos, retained, dup, msgid}` (indexed by `RE_*`) on success;
-- - `0` on timeout / empty poll;
-- - `-1` if the client channel has been closed.
public function mqtt_recv(sequence c, atom timeout_ms = -1)
	atom ch = c[MQ_MSG_CHAN]
	if timeout_ms < 0 then
		sequence r = chan_recv(ch)
		if r[1] = CHAN_OK then
			return r[2]
		end if
		return -1
	elsif timeout_ms = 0 then
		sequence r = chan_try_recv(ch)
		if r[1] = CHAN_OK then
			return r[2]
		elsif r[1] = CHAN_CLOSED then
			return -1
		end if
		return 0
	else
		sequence sel = chan_select({{SELECT_RECV, ch}}, timeout_ms / 1000.0)
		if sel[1] = SELECT_RECV then
			return sel[3]
		elsif sel[1] = SELECT_CLOSED then
			return -1
		end if
		return 0
	end if
end function

--**
-- Safely disconnect and release all resources associated with `c` (`[RISK-020]`).
--
-- Shutdown order:
-- 1. Set the shared closing flag so in-flight callbacks return immediately.
-- 2. Close `msg_chan` and `event_chan` to unblock any blocked `chan_send()`.
-- 3. Call `MQTTClient_disconnect()` and `MQTTClient_destroy()` so Paho's
--    internal thread finishes before resources are freed.
-- 4. Drain and destroy owned channels, shared flag, and C-heap context block.
--
-- An external channel supplied via `"out_chan"` is NOT closed or destroyed.
public procedure mqtt_close(sequence c, atom timeout_sec = 2)
	if length(c) < MQ_CLIENT_ID then
		return
	end if

	atom hndl = c[MQ_HANDLE]
	atom msg_chan = c[MQ_MSG_CHAN]
	atom event_chan = c[MQ_EVENT_CHAN]
	atom closing_flag = c[MQ_CLOSING_FLAG]
	atom ctx_ptr = c[MQ_CTX_PTR]

	-- 1) Prevent callbacks from emitting further items.
	if closing_flag != 0 then
		shared_set(closing_flag, 1)
	end if

	-- 2) Unblock any callback currently waiting inside chan_send().
	if msg_chan != 0 then
		chan_close(msg_chan)
	end if
	if event_chan != 0 then
		chan_close(event_chan)
	end if

	-- 3) Stop Paho's background thread for this handle before freeing memory.
	if hndl != 0 then
		{} = MQTTClient_disconnect(hndl, timeout_sec)
		MQTTClient_destroy(hndl)
	end if

	-- 4) Drain and release owned synchronization primitives and C-heap context.
	if msg_chan != 0 then
		sequence drained = chan_try_recv(msg_chan)
		while drained[1] = CHAN_OK do
			drained = chan_try_recv(msg_chan)
		end while
		chan_destroy(msg_chan)
	end if
	if event_chan != 0 then
		sequence drained = chan_try_recv(event_chan)
		while drained[1] = CHAN_OK do
			drained = chan_try_recv(event_chan)
		end while
		chan_destroy(event_chan)
	end if
	if closing_flag != 0 then
		shared_destroy(closing_flag)
	end if
	if ctx_ptr != NULL then
		atom id_ptr = peek_address(ctx_ptr + CTX_OFF_CLIENT_PTR)
		if id_ptr != NULL then
			free(id_ptr)
		end if
		free(ctx_ptr)
	end if
end procedure
