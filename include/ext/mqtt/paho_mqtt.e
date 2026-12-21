namespace MQTT

include std/dll.e
include std/machine.e
include std/sequence.e
include std/thread.e
include ext/mqtt/loader.e

atom paho_c_dll = get_paho_mqtt_dll()

-- Process-global one-time initialization guard (`[EINS-006]`).
constant g_init_mtx  = mutex_create()
constant g_init_done = shared_create(0)

--Constants--------------------------------------------------------------------
public constant default_connectOptions = {6, 60, 1, 1, NULL, "", "", 30, 0, NULL, 0, NULL, 0, NULL, 0, 0, 0, NULL, -1, 0}
public constant default_willOptions = {NULL, NULL, 0, 0}

--Return Codes
public constant
	MQTTCLIENT_RECEIVE_TIMEOUT = 1,
	MQTTCLIENT_SUCCESS = 0,
	MQTTCLIENT_FAILURE = -1,
	MQTTCLIENT_PERSISTENCE_ERROR = -2,
	MQTTCLIENT_DISCONNECTED = -3,
	MQTTCLIENT_MAX_MESSAGES_INFLIGHT = -4,
	MQTTCLIENT_BAD_UTF8_STRING = -5,
	MQTTCLIENT_NULL_PARAMETER = -6,
	MQTTCLIENT_TOPICNAME_TRUNCATED = -7,
	MQTTCLIENT_BAD_STRUCTURE = -8,
	MQTTCLIENT_BAD_QOS = -9,
	MQTTCLIENT_SSL_NOT_SUPPORTED = -10,
	MQTTCLIENT_BAD_MQTT_VERSION = -11,
	MQTTCLIENT_BAD_PROTOCOL = -14,
	MQTTCLIENT_BAD_MQTT_OPTION = -15,
	MQTTCLIENT_WRONG_MQTT_VERSION = -16,
	MQTT_BAD_SUBSCRIBE = #80

--MQTT Protocol Versions
public constant
	MQTTVERSION_DEFAULT = 0,
	MQTTVERSION_3_1 = 3,
	MQTTVERSION_3_1_1 = 4,
	MQTTVERSION_5 = 5

--Persistence Options
public constant
	MQTTCLIENT_PERSISTENCE_DEFAULT = 0,
	MQTTCLIENT_PERSISTENCE_NONE = 1,
	MQTTCLIENT_PERSISTENCE_USER = 2

--Client Options
public enum
	CO_STRUCT_VERSION,
	CO_KEEPALIVEINTERVAL,
	CO_CLEANSESSION,
	CO_RELIABLE,
	CO_WILL,
	CO_USERNAME,
	CO_PASSWORD,
	CO_CONNECTTIMEOUT,
	CO_RETRYINTERVAL,
	CO_SSL,
	CO_SERVERURICOUNT,
	CO_SERVERURIS,
	CO_MQTTVERSION,
	CO_SERVERURI_RETURNED,
	CO_MQTTVERSION_RETURNED,
	CO_SESSIONPRESENT_RETURNED,
	CO_LEN,
	CO_DATA,
	CO_MAXINFLIGHTMESSAGES,
	CO_CLEANSTART

--Will Options
public enum
	WL_TOPIC,
	WL_MESSAGE,
	WL_RETAINED,
	WL_QOS

--Receive fields
public enum
	RE_TOPICNAME,
	RE_MESSAGE,
	RE_QOS,
	RE_RETAINED,
	RE_DUP,
	RE_MSGID

--Trace Levels (matches enum MQTTCLIENT_TRACE_LEVELS starting at 1)
public enum
	MQTTCLIENT_TRACE_MAXIMUM = 1,
	MQTTCLIENT_TRACE_MEDIUM,
	MQTTCLIENT_TRACE_MINIMUM,
	MQTTCLIENT_TRACE_PROTOCOL,
	MQTTCLIENT_TRACE_ERROR,
	MQTTCLIENT_TRACE_SEVERE,
	MQTTCLIENT_TRACE_FATAL

--C_Func Helpers---------------------------------------------------------------
function bind_c_func(atom lib, sequence name, sequence args, atom ret_type)
	integer rid = define_c_func(lib, name, args, ret_type)
	if rid = -1 then
		puts(2, "Error binding C function: " & name & "\n")
		abort(1)
	end if
	return rid
end function

function bind_c_proc(atom lib, sequence name, sequence args)
	integer rid = define_c_proc(lib, name, args)
	if rid = -1 then
		puts(2, "Error binding C procedure: " & name & "\n")
		abort(1)
	end if
	return rid
end function

--C_Func-----------------------------------------------------------------------
-- Note: Asynchronous callback API (MQTTClient_setCallbacks) will be re-enabled
-- in Phase 2 on top of Threaded Euphoria's auto-attach foreign thread runtime.
atom xMQTTClient_connect = bind_c_func(paho_c_dll, c_sym("MQTTClient_connect"), {C_POINTER, C_POINTER}, C_INT)
atom xMQTTClient_create = bind_c_func(paho_c_dll, c_sym("MQTTClient_create"), {C_POINTER, C_POINTER, C_POINTER, C_INT, C_POINTER}, C_INT)
atom xMQTTClient_destroy = bind_c_proc(paho_c_dll, c_sym("MQTTClient_destroy"), {C_POINTER})
atom xMQTTClient_disconnect = bind_c_func(paho_c_dll, c_sym("MQTTClient_disconnect"), {C_POINTER, C_INT}, C_INT)
atom xMQTTClient_free = bind_c_proc(paho_c_dll, c_sym("MQTTClient_free"), {C_POINTER})
atom xMQTTClient_freeMessage = bind_c_proc(paho_c_dll, c_sym("MQTTClient_freeMessage"), {C_POINTER})
atom xMQTTClient_getPendingDeliveryTokens = bind_c_func(paho_c_dll, c_sym("MQTTClient_getPendingDeliveryTokens"), {C_POINTER, C_POINTER}, C_INT)
atom xMQTTClient_getVersionInfo = bind_c_func(paho_c_dll, c_sym("MQTTClient_getVersionInfo"), {}, C_POINTER)
atom xMQTTClient_global_init = bind_c_proc(paho_c_dll, c_sym("MQTTClient_global_init"), {C_POINTER})
atom xMQTTClient_isConnected = bind_c_func(paho_c_dll, c_sym("MQTTClient_isConnected"), {C_POINTER}, C_INT)
atom xMQTTClient_publish = bind_c_func(paho_c_dll, c_sym("MQTTClient_publish"), {C_POINTER, C_POINTER, C_INT, C_POINTER, C_INT, C_INT, C_POINTER}, C_INT)
atom xMQTTClient_receive = bind_c_func(paho_c_dll, c_sym("MQTTClient_receive"), {C_POINTER, C_POINTER, C_POINTER, C_POINTER, C_ULONG}, C_INT)
atom xMQTTClient_setTraceCallback = bind_c_proc(paho_c_dll, c_sym("MQTTClient_setTraceCallback"), {C_POINTER})
atom xMQTTClient_setTraceLevel = bind_c_proc(paho_c_dll, c_sym("MQTTClient_setTraceLevel"), {C_INT})
atom xMQTTClient_strerror = bind_c_func(paho_c_dll, c_sym("MQTTClient_strerror"), {C_INT}, C_POINTER)
atom xMQTTClient_subscribe = bind_c_func(paho_c_dll, c_sym("MQTTClient_subscribe"), {C_POINTER, C_POINTER, C_INT}, C_INT)
atom xMQTTClient_subscribeMany = bind_c_func(paho_c_dll, c_sym("MQTTClient_subscribeMany"), {C_POINTER, C_INT, C_POINTER, C_POINTER}, C_INT)
atom xMQTTClient_unsubscribe = bind_c_func(paho_c_dll, c_sym("MQTTClient_unsubscribe"), {C_POINTER, C_POINTER}, C_INT)
atom xMQTTClient_unsubscribeMany = bind_c_func(paho_c_dll, c_sym("MQTTClient_unsubscribeMany"), {C_POINTER, C_INT, C_POINTER}, C_INT)
atom xMQTTClient_waitForCompletion = bind_c_func(paho_c_dll, c_sym("MQTTClient_waitForCompletion"), {C_POINTER, C_INT, C_ULONG}, C_INT)
atom xMQTTClient_yield = bind_c_proc(paho_c_dll, c_sym("MQTTClient_yield"), {})

--Local Variables--------------------------------------------------------------
integer current_rid_trace = -1
atom cb_trace = 0

--Local Functions--------------------------------------------------------------
function make_callback(integer rid)
	ifdef WINDOWS then
		return call_back({'+', rid})
	elsedef
		return call_back(rid)
	end ifdef
end function

--Trace Dispatcher-------------------------------------------------------------
-- Safe in single-threaded (synchronous) mode because Paho emits traces only
-- on the calling thread during MQTTClient_* calls.
function trace_dispatcher(atom level, atom ptr_message)
	if current_rid_trace >= 0 then
		sequence msg = ""
		if ptr_message != NULL then
			msg = peek_string(ptr_message)
		end if
		call_proc(current_rid_trace, {level, msg})
	end if
	return 0
end function

--MQTT Functions---------------------------------------------------------------
public function MQTTClient_connect(atom hndl, sequence options = default_connectOptions)
	atom ptr_username = NULL
	atom ptr_password = NULL
	atom ptr_will = NULL
	atom ptr_will_topic = NULL
	atom ptr_will_message = NULL
	atom ptr_server_uris = NULL

	-- Handle username and password independently (NULL or "" means omitted)
	if sequence(options[CO_USERNAME]) and length(options[CO_USERNAME]) > 0 then
		ptr_username = allocate_string(options[CO_USERNAME])
	end if
	if sequence(options[CO_PASSWORD]) and length(options[CO_PASSWORD]) > 0 then
		ptr_password = allocate_string(options[CO_PASSWORD])
	end if
	options[CO_USERNAME] = ptr_username
	options[CO_PASSWORD] = ptr_password

	-- Handle optional serverURIs list of strings
	if sequence(options[CO_SERVERURIS]) and length(options[CO_SERVERURIS]) > 0 then
		ptr_server_uris = allocate_string_pointer_array(options[CO_SERVERURIS])
		options[CO_SERVERURICOUNT] = length(options[CO_SERVERURIS])
		options[CO_SERVERURIS] = ptr_server_uris
	elsif sequence(options[CO_SERVERURIS]) then
		options[CO_SERVERURICOUNT] = 0
		options[CO_SERVERURIS] = NULL
	end if

	-- Handle optional Last Will and Testament (LWT)
	if sequence(options[CO_WILL]) then
		if sequence(options[CO_WILL][WL_TOPIC]) then
			ptr_will_topic = allocate_string(options[CO_WILL][WL_TOPIC])
		end if
		if sequence(options[CO_WILL][WL_MESSAGE]) then
			ptr_will_message = allocate_string(options[CO_WILL][WL_MESSAGE])
		end if

		-- Build MQTTClient_willOptions structure
		ifdef BITS64 then
			ptr_will = allocate_data(48)
			mem_set(ptr_will, 0, 48)
			poke(ptr_will, "MQTW")
			poke4(ptr_will + 4, 1) -- struct_version
			poke8(ptr_will + 8, ptr_will_topic)
			poke8(ptr_will + 16, ptr_will_message)
			poke4(ptr_will + 24, options[CO_WILL][WL_RETAINED])
			poke4(ptr_will + 28, options[CO_WILL][WL_QOS])
			poke4(ptr_will + 32, 0)    -- payload.len
			poke8(ptr_will + 40, NULL) -- payload.data
		elsedef
			ptr_will = allocate_data(32)
			mem_set(ptr_will, 0, 32)
			poke(ptr_will, "MQTW")
			poke4(ptr_will + 4, 1) -- struct_version
			poke4(ptr_will + 8, ptr_will_topic)
			poke4(ptr_will + 12, ptr_will_message)
			poke4(ptr_will + 16, options[CO_WILL][WL_RETAINED])
			poke4(ptr_will + 20, options[CO_WILL][WL_QOS])
			poke4(ptr_will + 24, 0)    -- payload.len
			poke4(ptr_will + 28, NULL) -- payload.data
		end ifdef

		options[CO_WILL] = ptr_will
	end if

	-- Build MQTTClient_connectOptions structure
	atom MQTTClient_connectOptions
	ifdef BITS64 then
		MQTTClient_connectOptions = allocate_data(128)
		mem_set(MQTTClient_connectOptions, 0, 128)
		poke(MQTTClient_connectOptions, "MQTC") -- must be MQTC
		poke4(MQTTClient_connectOptions + 4,   options[CO_STRUCT_VERSION])
		poke4(MQTTClient_connectOptions + 8,   options[CO_KEEPALIVEINTERVAL])
		poke4(MQTTClient_connectOptions + 12,  options[CO_CLEANSESSION])
		poke4(MQTTClient_connectOptions + 16,  options[CO_RELIABLE])
		poke8(MQTTClient_connectOptions + 24,  options[CO_WILL])
		poke8(MQTTClient_connectOptions + 32,  options[CO_USERNAME])
		poke8(MQTTClient_connectOptions + 40,  options[CO_PASSWORD])
		poke4(MQTTClient_connectOptions + 48,  options[CO_CONNECTTIMEOUT])
		poke4(MQTTClient_connectOptions + 52,  options[CO_RETRYINTERVAL])
		poke8(MQTTClient_connectOptions + 56,  options[CO_SSL])
		poke4(MQTTClient_connectOptions + 64,  options[CO_SERVERURICOUNT])
		poke8(MQTTClient_connectOptions + 72,  options[CO_SERVERURIS])
		poke4(MQTTClient_connectOptions + 80,  options[CO_MQTTVERSION])
		poke8(MQTTClient_connectOptions + 88,  options[CO_SERVERURI_RETURNED])
		poke4(MQTTClient_connectOptions + 96,  options[CO_MQTTVERSION_RETURNED])
		poke4(MQTTClient_connectOptions + 100, options[CO_SESSIONPRESENT_RETURNED])
		poke4(MQTTClient_connectOptions + 104, options[CO_LEN])
		poke8(MQTTClient_connectOptions + 112, options[CO_DATA])
		poke4(MQTTClient_connectOptions + 120, options[CO_MAXINFLIGHTMESSAGES])
		poke4(MQTTClient_connectOptions + 124, options[CO_CLEANSTART])
	elsedef
		MQTTClient_connectOptions = allocate_data(84)
		mem_set(MQTTClient_connectOptions, 0, 84)
		poke(MQTTClient_connectOptions, "MQTC") -- must be MQTC
		poke4(MQTTClient_connectOptions + 4, options[1..20])
	end ifdef

	atom ret = c_func(xMQTTClient_connect, {hndl, MQTTClient_connectOptions})

	free(MQTTClient_connectOptions)

	if ptr_username != NULL then
		free(ptr_username)
	end if
	if ptr_password != NULL then
		free(ptr_password)
	end if
	if ptr_will_topic != NULL then
		free(ptr_will_topic)
	end if
	if ptr_will_message != NULL then
		free(ptr_will_message)
	end if
	if ptr_will != NULL then
		free(ptr_will)
	end if
	if ptr_server_uris != NULL then
		free_pointer_array(ptr_server_uris)
	end if

	return ret
end function

public function MQTTClient_create(sequence server_uri, sequence client_id, atom persistence_type = MQTTCLIENT_PERSISTENCE_NONE, object persistence_context = NULL)
	MQTTClient_global_init()
	atom hndl = allocate_data(ADDRESS_LENGTH)
	poke_address(hndl, 0)
	atom ptr_server_uri = allocate_string(server_uri)
	atom ptr_client_id = allocate_string(client_id)

	atom ptr_persistence_ctx = NULL
	integer persistence_ctx_allocated = 0
	if sequence(persistence_context) then
		if length(persistence_context) > 0 then
			ptr_persistence_ctx = allocate_string(persistence_context)
			persistence_ctx_allocated = 1
		end if
	else
		ptr_persistence_ctx = persistence_context
	end if

	atom ret = c_func(xMQTTClient_create, {hndl, ptr_server_uri, ptr_client_id, persistence_type, ptr_persistence_ctx})
	if ret = MQTTCLIENT_SUCCESS then
		ret = peek_address(hndl)
	end if

	if persistence_ctx_allocated then
		free(ptr_persistence_ctx)
	end if
	free(ptr_server_uri)
	free(ptr_client_id)
	free(hndl)

	return ret
end function

public procedure MQTTClient_destroy(atom hndl)
	if hndl != NULL then
		atom ptr_hndl = allocate_data(ADDRESS_LENGTH)
		poke_address(ptr_hndl, hndl)
		c_proc(xMQTTClient_destroy, {ptr_hndl})
		free(ptr_hndl)
	end if
end procedure

public function MQTTClient_disconnect(atom hndl, atom timeout)
	return c_func(xMQTTClient_disconnect, {hndl, timeout * 1000})
end function

public procedure MQTTClient_free(atom pointer)
	if pointer != NULL then
		c_proc(xMQTTClient_free, {pointer})
	end if
end procedure

public procedure MQTTClient_freeMessage(atom ptr_msg)
	if ptr_msg != NULL then
		atom ptr_struct = allocate_data(ADDRESS_LENGTH)
		poke_address(ptr_struct, ptr_msg)
		c_proc(xMQTTClient_freeMessage, {ptr_struct})
		free(ptr_struct)
	end if
end procedure

public function MQTTClient_getPendingDeliveryTokens(atom hndl)
	object tokens = {}
	atom ptr_tokens = allocate_data(ADDRESS_LENGTH)
	poke_address(ptr_tokens, 0)

	atom ret = c_func(xMQTTClient_getPendingDeliveryTokens, {hndl, ptr_tokens})

	if ret = MQTTCLIENT_SUCCESS then
		atom tokens_ptr = peek_address(ptr_tokens)
		if tokens_ptr != NULL then
			atom n = 0
			while 1 do
				atom token = peek4s(tokens_ptr + n)
				if token != -1 then
					tokens = append(tokens, token)
					n += 4
				else
					exit
				end if
			end while
			MQTTClient_free(tokens_ptr)
		end if
	else
		tokens = ret
	end if

	free(ptr_tokens)

	return tokens
end function

public function MQTTClient_getVersionInfo()
	sequence info = {}
	atom ptr = c_func(xMQTTClient_getVersionInfo, {})
	if ptr != NULL then
		while 1 do
			atom name_ptr = peek_address(ptr)
			if name_ptr = NULL then
				exit
			end if
			atom val_ptr = peek_address(ptr + ADDRESS_LENGTH)
			sequence val_str = ""
			if val_ptr != NULL then
				val_str = peek_string(val_ptr)
			end if
			info = append(info, {peek_string(name_ptr), val_str})
			ptr += ADDRESS_LENGTH * 2
		end while
	end if
	return info
end function

public procedure MQTTClient_global_init(atom do_open_ssl = -1)
	if shared_get(g_init_done) != 0 then
		return
	end if
	mutex_lock(g_init_mtx)
	if shared_get(g_init_done) = 0 then
		atom ssl_flag = do_open_ssl
		if ssl_flag < 0 then
			ssl_flag = paho_has_ssl()
		end if
		atom MQTTClient_init_options = allocate_data(4 * 3)
		poke(MQTTClient_init_options, "MQTG") -- must be MQTG
		poke4(MQTTClient_init_options + 4, 0) -- must be 0
		poke4(MQTTClient_init_options + 8, ssl_flag)
		c_proc(xMQTTClient_global_init, {MQTTClient_init_options})
		free(MQTTClient_init_options)
		shared_set(g_init_done, 1)
	end if
	mutex_unlock(g_init_mtx)
end procedure

public function MQTTClient_isGlobalInitialized()
	return shared_get(g_init_done) != 0
end function

public function MQTTClient_isConnected(atom hndl)
	return c_func(xMQTTClient_isConnected, {hndl})
end function

public function MQTTClient_publish(atom hndl, sequence topicName, sequence payload, atom qos, atom retained)
	atom ptr_topicName = allocate_string(topicName)
	atom ptr_payload = NULL
	if length(payload) > 0 then
		ptr_payload = allocate_data(length(payload))
		poke(ptr_payload, payload)
	end if
	atom ptr_token = allocate_data(4)
	poke4(ptr_token, 0)

	atom ret = c_func(xMQTTClient_publish, {hndl, ptr_topicName, length(payload), ptr_payload, qos, retained, ptr_token})
	if ret = MQTTCLIENT_SUCCESS then
		ret = peek4s(ptr_token)
	end if

	free(ptr_topicName)
	if ptr_payload != NULL then
		free(ptr_payload)
	end if
	free(ptr_token)

	return ret
end function

public function MQTTClient_receive(atom hndl, atom timeout)
	atom ptr_topicName = allocate_data(ADDRESS_LENGTH)
	atom ptr_topicLen = allocate_data(4)
	atom ptr_clientMessage = allocate_data(ADDRESS_LENGTH)

	poke_address(ptr_topicName, 0)
	poke4(ptr_topicLen, 0)
	poke_address(ptr_clientMessage, 0)

	object ret = c_func(xMQTTClient_receive, {hndl, ptr_topicName, ptr_topicLen, ptr_clientMessage, timeout * 1000})
	atom topic_ptr = peek_address(ptr_topicName)
	atom msg_ptr = peek_address(ptr_clientMessage)

	if ret = MQTTCLIENT_SUCCESS or ret = MQTTCLIENT_TOPICNAME_TRUNCATED then
		-- returns NULL message pointer on timeout
		if msg_ptr = NULL then
			ret = MQTTCLIENT_RECEIVE_TIMEOUT
		else
			integer topic_len = peek4s(ptr_topicLen)
			sequence topicName = ""
			if topic_ptr != NULL then
				if topic_len > 0 then
					topicName = peek({topic_ptr, topic_len})
				else
					topicName = peek_string(topic_ptr)
				end if
			end if

			integer payload_len = peek4s(msg_ptr + 8)
			atom payload_ptr
			atom qos, retained, dup, msgid

			ifdef BITS64 then
				payload_ptr = peek8u(msg_ptr + 16)
				qos = peek4s(msg_ptr + 24)
				retained = peek4s(msg_ptr + 28)
				dup = peek4s(msg_ptr + 32)
				msgid = peek4s(msg_ptr + 36)
			elsedef
				payload_ptr = peek4u(msg_ptr + 12)
				qos = peek4s(msg_ptr + 16)
				retained = peek4s(msg_ptr + 20)
				dup = peek4s(msg_ptr + 24)
				msgid = peek4s(msg_ptr + 28)
			end ifdef

			sequence message = ""
			if payload_len > 0 and payload_ptr != NULL then
				message = peek({payload_ptr, payload_len})
			end if

			ret = {topicName, message, qos, retained, dup, msgid}
		end if
	end if

	if msg_ptr != NULL then
		MQTTClient_freeMessage(msg_ptr)
	end if
	if topic_ptr != NULL then
		MQTTClient_free(topic_ptr)
	end if

	free(ptr_topicName)
	free(ptr_topicLen)
	free(ptr_clientMessage)

	return ret
end function

public procedure MQTTClient_setTraceCallback(integer rid_trace)
	if rid_trace < 0 then
		current_rid_trace = -1
		c_proc(xMQTTClient_setTraceCallback, {NULL})
	else
		current_rid_trace = rid_trace
		if cb_trace = 0 then
			cb_trace = make_callback(routine_id("trace_dispatcher"))
		end if
		c_proc(xMQTTClient_setTraceCallback, {cb_trace})
	end if
end procedure

public procedure MQTTClient_setTraceLevel(integer level)
	c_proc(xMQTTClient_setTraceLevel, {level})
end procedure

public function MQTTClient_strerror(atom code)
	atom ret = c_func(xMQTTClient_strerror, {code})
	-- Do not free after use
	if ret = NULL then
		return sprintf("Unknown error (%d)", {code})
	end if
	return peek_string(ret)
end function

public function MQTTClient_subscribe(atom hndl, sequence topic, atom qos)
	atom ptr_topic = allocate_string(topic)
	atom ret = c_func(xMQTTClient_subscribe, {hndl, ptr_topic, qos})
	free(ptr_topic)
	return ret
end function

public function MQTTClient_subscribeMany(atom hndl, sequence topics)
	if length(topics) = 0 then
		return MQTTCLIENT_SUCCESS
	end if
	atom ptr_topics = allocate_string_pointer_array(vslice(topics, 1))
	atom ptr_qos = allocate_data(length(topics) * 4)
	poke4(ptr_qos, vslice(topics, 2))
	atom ret = c_func(xMQTTClient_subscribeMany, {hndl, length(topics), ptr_topics, ptr_qos})
	free_pointer_array(ptr_topics)
	free(ptr_qos)
	return ret
end function

public function MQTTClient_unsubscribe(atom hndl, sequence topic)
	atom ptr_topic = allocate_string(topic)
	atom ret = c_func(xMQTTClient_unsubscribe, {hndl, ptr_topic})
	free(ptr_topic)
	return ret
end function

public function MQTTClient_unsubscribeMany(atom hndl, sequence topics)
	if length(topics) = 0 then
		return MQTTCLIENT_SUCCESS
	end if
	atom ptr_topics = allocate_string_pointer_array(topics)
	atom ret = c_func(xMQTTClient_unsubscribeMany, {hndl, length(topics), ptr_topics})
	free_pointer_array(ptr_topics)
	return ret
end function

public function MQTTClient_waitForCompletion(atom hndl, atom token, atom timeout)
	return c_func(xMQTTClient_waitForCompletion, {hndl, token, timeout * 1000})
end function

public procedure MQTTClient_yield()
	c_proc(xMQTTClient_yield, {})
end procedure
