namespace MQTT

include std/dll.e
include std/machine.e
include std/sequence.e
include std/text.e
include std/thread.e
include ext/mqtt/loader.e

atom paho_c_dll = get_paho_mqtt_dll()

-- Process-global one-time initialization guard (`[EINS-006]`).
constant g_init_mtx  = mutex_create()
constant g_init_done = shared_create(0)
constant g_cb_mtx    = mutex_create()
constant g_ctx_mtx   = mutex_create()

--Constants--------------------------------------------------------------------
public constant default_connectOptions = {6, 60, 1, 1, NULL, "", "", 30, 0, NULL, 0, NULL, 0, NULL, 0, 0, 0, NULL, -1, 0}
public constant default_willOptions = {NULL, NULL, 0, 0}

--TLS/SSL Protocol Versions
public constant
	MQTT_SSL_VERSION_DEFAULT = 0,
	MQTT_SSL_VERSION_TLS_1_0 = 1,
	MQTT_SSL_VERSION_TLS_1_1 = 2,
	MQTT_SSL_VERSION_TLS_1_2 = 3

--Default MQTTClient_SSLOptions initializer (matches struct_version = 5)
public constant default_sslOptions = {
	5,                          -- SO_STRUCT_VERSION
	NULL,                       -- SO_TRUSTSTORE
	NULL,                       -- SO_KEYSTORE
	NULL,                       -- SO_PRIVATEKEY
	NULL,                       -- SO_PRIVATEKEYPASSWORD
	NULL,                       -- SO_ENABLEDCIPHERSUITES
	1,                          -- SO_ENABLESERVERCERTAUTH
	MQTT_SSL_VERSION_DEFAULT,   -- SO_SSLVERSION
	0,                          -- SO_VERIFY
	NULL,                       -- SO_CAPATH
	NULL,                       -- SO_SSL_ERROR_CB
	NULL,                       -- SO_SSL_ERROR_CONTEXT
	NULL,                       -- SO_SSL_PSK_CB
	NULL,                       -- SO_SSL_PSK_CONTEXT
	0,                          -- SO_DISABLEDEFAULTTRUSTSTORE
	NULL,                       -- SO_PROTOS
	0                           -- SO_PROTOS_LEN
}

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

--SSL Options (MQTTClient_SSLOptions, struct_version = 5)
public enum
	SO_STRUCT_VERSION,
	SO_TRUSTSTORE,
	SO_KEYSTORE,
	SO_PRIVATEKEY,
	SO_PRIVATEKEYPASSWORD,
	SO_ENABLEDCIPHERSUITES,
	SO_ENABLESERVERCERTAUTH,
	SO_SSLVERSION,
	SO_VERIFY,
	SO_CAPATH,
	SO_SSL_ERROR_CB,
	SO_SSL_ERROR_CONTEXT,
	SO_SSL_PSK_CB,
	SO_SSL_PSK_CONTEXT,
	SO_DISABLEDEFAULTTRUSTSTORE,
	SO_PROTOS,
	SO_PROTOS_LEN

--Message Arrived fields (passed to messageArrived callback)
public enum
	MA_PAYLOADLEN,
	MA_PAYLOAD,
	MA_QOS,
	MA_RETAINED,
	MA_DUP,
	MA_MSGID,
	MA_PROPERTY_COUNT,
	MA_PROPERTY_MAX_COUNT,
	MA_PROPERTY_LENGTH,
	MA_PROPERTY_ARRAY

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
atom xMQTTClient_setCallbacks = bind_c_func(paho_c_dll, c_sym("MQTTClient_setCallbacks"), {C_POINTER, C_POINTER, C_POINTER, C_POINTER, C_POINTER}, C_INT)
atom xMQTTClient_setTraceCallback = bind_c_proc(paho_c_dll, c_sym("MQTTClient_setTraceCallback"), {C_POINTER})
atom xMQTTClient_setTraceLevel = bind_c_proc(paho_c_dll, c_sym("MQTTClient_setTraceLevel"), {C_INT})
atom xMQTTClient_strerror = bind_c_func(paho_c_dll, c_sym("MQTTClient_strerror"), {C_INT}, C_POINTER)
atom xMQTTClient_subscribe = bind_c_func(paho_c_dll, c_sym("MQTTClient_subscribe"), {C_POINTER, C_POINTER, C_INT}, C_INT)
atom xMQTTClient_subscribeMany = bind_c_func(paho_c_dll, c_sym("MQTTClient_subscribeMany"), {C_POINTER, C_INT, C_POINTER, C_POINTER}, C_INT)
atom xMQTTClient_unsubscribe = bind_c_func(paho_c_dll, c_sym("MQTTClient_unsubscribe"), {C_POINTER, C_POINTER}, C_INT)
atom xMQTTClient_unsubscribeMany = bind_c_func(paho_c_dll, c_sym("MQTTClient_unsubscribeMany"), {C_POINTER, C_INT, C_POINTER}, C_INT)
atom xMQTTClient_waitForCompletion = bind_c_func(paho_c_dll, c_sym("MQTTClient_waitForCompletion"), {C_POINTER, C_INT, C_ULONG}, C_INT)
atom xMQTTClient_yield = bind_c_proc(paho_c_dll, c_sym("MQTTClient_yield"), {})

--Callback Context Struct Offsets (C heap, read directly by foreign Paho thread)
ifdef BITS64 then
	constant CB_PTR_BYTES = 8
	constant CB_CTX_SIZE  = 32
elsedef
	constant CB_PTR_BYTES = 4
	constant CB_CTX_SIZE  = 24
end ifdef

constant
	CB_OFF_HNDL         = 0,
	CB_OFF_RID_MA       = CB_PTR_BYTES,
	CB_OFF_RID_DC       = CB_PTR_BYTES + 4,
	CB_OFF_RID_CL       = CB_PTR_BYTES + 8,
	CB_OFF_HAS_USER_CTX = CB_PTR_BYTES + 12,
	CB_OFF_USER_CTX     = CB_PTR_BYTES + 16

--Local Variables--------------------------------------------------------------
integer current_rid_trace = -1
atom cb_trace = 0
atom cb_messageArrived = 0
atom cb_deliveryComplete = 0
atom cb_connectionLost = 0

-- Client metadata tracked on owning thread(s) under g_ctx_mtx only.
-- Foreign Paho callback threads NEVER read or mutate this sequence.
-- Each entry: {hndl, ptr_context, is_tls_uri}
sequence client_meta = {}

--Local Functions--------------------------------------------------------------
function is_tls_uri(sequence uri)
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

procedure register_client_meta(atom hndl, integer is_tls)
	mutex_lock(g_ctx_mtx)
	for i = 1 to length(client_meta) do
		if client_meta[i][1] = hndl then
			client_meta[i][3] = is_tls
			mutex_unlock(g_ctx_mtx)
			return
		end if
	end for
	client_meta = append(client_meta, {hndl, NULL, is_tls})
	mutex_unlock(g_ctx_mtx)
end procedure

function client_is_tls(atom hndl)
	integer res = 0
	mutex_lock(g_ctx_mtx)
	for i = 1 to length(client_meta) do
		if client_meta[i][1] = hndl then
			res = client_meta[i][3]
			exit
		end if
	end for
	mutex_unlock(g_ctx_mtx)
	return res
end function

function replace_client_ctx(atom hndl, atom new_ctx)
	atom old_ctx = NULL
	mutex_lock(g_ctx_mtx)
	integer found = 0
	for i = 1 to length(client_meta) do
		if client_meta[i][1] = hndl then
			old_ctx = client_meta[i][2]
			client_meta[i][2] = new_ctx
			found = 1
			exit
		end if
	end for
	if not found then
		client_meta = append(client_meta, {hndl, new_ctx, 0})
	end if
	mutex_unlock(g_ctx_mtx)
	return old_ctx
end function

function take_client_ctx(atom hndl)
	atom old_ctx = NULL
	mutex_lock(g_ctx_mtx)
	for i = 1 to length(client_meta) do
		if client_meta[i][1] = hndl then
			old_ctx = client_meta[i][2]
			client_meta = remove(client_meta, i)
			exit
		end if
	end for
	mutex_unlock(g_ctx_mtx)
	return old_ctx
end function

function make_callback(integer rid)
	ifdef WINDOWS then
		return call_back({'+', rid})
	elsedef
		return call_back(rid)
	end ifdef
end function

function alloc_opt_cstr(object val)
	if sequence(val) and length(val) > 0 then
		return allocate_string(val)
	end if
	return NULL
end function

function is_empty_opt_str(object val)
	if atom(val) then
		return val = NULL
	end if
	return length(val) = 0
end function

--Async Callback Dispatchers---------------------------------------------------
-- These dispatchers execute on Paho's internal background C thread (which
-- Threaded Euphoria auto-attaches). User callbacks MUST communicate state
-- exclusively via `chan_send`, `thread_send`, `shared_*`, or `mutex_*`, and
-- MUST NOT read/write ordinary module globals (`[EINS-007]`).
function messageArrived_dispatcher(atom ptr_context, atom ptr_topicName, integer topicLen, atom ptr_client_message)
	sequence topicName = ""
	if ptr_topicName != NULL then
		if topicLen > 0 then
			topicName = peek({ptr_topicName, topicLen})
		else
			topicName = peek_string(ptr_topicName)
		end if
	end if

	sequence message = repeat(0, 10)
	if ptr_client_message != NULL then
		integer payload_len = peek4s(ptr_client_message + 8)
		atom payload_ptr
		ifdef BITS64 then
			payload_ptr = peek8u(ptr_client_message + 16)
			message[MA_QOS]                = peek4s(ptr_client_message + 24)
			message[MA_RETAINED]           = peek4s(ptr_client_message + 28)
			message[MA_DUP]                = peek4s(ptr_client_message + 32)
			message[MA_MSGID]              = peek4s(ptr_client_message + 36)
			message[MA_PROPERTY_COUNT]     = peek4s(ptr_client_message + 40)
			message[MA_PROPERTY_MAX_COUNT] = peek4s(ptr_client_message + 44)
			message[MA_PROPERTY_LENGTH]    = peek4s(ptr_client_message + 48)
		elsedef
			payload_ptr = peek4u(ptr_client_message + 12)
			message[MA_QOS]                = peek4s(ptr_client_message + 16)
			message[MA_RETAINED]           = peek4s(ptr_client_message + 20)
			message[MA_DUP]                = peek4s(ptr_client_message + 24)
			message[MA_MSGID]              = peek4s(ptr_client_message + 28)
			message[MA_PROPERTY_COUNT]     = peek4s(ptr_client_message + 32)
			message[MA_PROPERTY_MAX_COUNT] = peek4s(ptr_client_message + 36)
			message[MA_PROPERTY_LENGTH]    = peek4s(ptr_client_message + 40)
		end ifdef
		-- Property array memory is released by MQTTClient_freeMessage() below.
		message[MA_PROPERTY_ARRAY] = NULL
		message[MA_PAYLOADLEN] = payload_len
		if payload_len > 0 and payload_ptr != NULL then
			message[MA_PAYLOAD] = peek({payload_ptr, payload_len})
		else
			message[MA_PAYLOAD] = ""
		end if
	else
		message[MA_PAYLOAD] = ""
	end if

	-- Always release Paho-allocated buffers before invoking user callback.
	if ptr_client_message != NULL then
		MQTTClient_freeMessage(ptr_client_message)
	end if
	if ptr_topicName != NULL then
		MQTTClient_free(ptr_topicName)
	end if

	if ptr_context = NULL then
		return 1
	end if
	integer rid_ma = peek4s(ptr_context + CB_OFF_RID_MA)
	if rid_ma < 0 then
		return 1
	end if

	if peek4s(ptr_context + CB_OFF_HAS_USER_CTX) != 0 then
		atom user_ctx = peek_address(ptr_context + CB_OFF_USER_CTX)
		return call_func(rid_ma, {user_ctx, topicName, message})
	else
		return call_func(rid_ma, {topicName, message})
	end if
end function

function deliveryComplete_dispatcher(atom ptr_context, integer token)
	if ptr_context = NULL then
		return 0
	end if
	integer rid_dc = peek4s(ptr_context + CB_OFF_RID_DC)
	if rid_dc < 0 then
		return 0
	end if

	if peek4s(ptr_context + CB_OFF_HAS_USER_CTX) != 0 then
		atom user_ctx = peek_address(ptr_context + CB_OFF_USER_CTX)
		call_proc(rid_dc, {user_ctx, token})
	else
		call_proc(rid_dc, {token})
	end if
	return 0
end function

function connectionLost_dispatcher(atom ptr_context, atom ptr_cause)
	if ptr_context = NULL then
		return 0
	end if
	integer rid_cl = peek4s(ptr_context + CB_OFF_RID_CL)
	if rid_cl < 0 then
		return 0
	end if

	sequence cause = ""
	if ptr_cause != NULL then
		cause = peek_string(ptr_cause)
	end if

	if peek4s(ptr_context + CB_OFF_HAS_USER_CTX) != 0 then
		atom user_ctx = peek_address(ptr_context + CB_OFF_USER_CTX)
		call_proc(rid_cl, {user_ctx, cause})
	else
		call_proc(rid_cl, {cause})
	end if
	return 0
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
	atom ptr_ssl = NULL
	atom ptr_ssl_trust = NULL
	atom ptr_ssl_key = NULL
	atom ptr_ssl_priv = NULL
	atom ptr_ssl_priv_pw = NULL
	atom ptr_ssl_ciphers = NULL
	atom ptr_ssl_capath = NULL
	atom ptr_ssl_protos = NULL

	-- Handle username and password independently (NULL or "" means omitted)
	ptr_username = alloc_opt_cstr(options[CO_USERNAME])
	ptr_password = alloc_opt_cstr(options[CO_PASSWORD])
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

	-- Handle optional SSL/TLS options (or auto-default for ssl:// / wss:// URIs)
	object ssl_opt = options[CO_SSL]
	if not sequence(ssl_opt) and ssl_opt = NULL and client_is_tls(hndl) then
		ssl_opt = default_sslOptions
	end if
	if sequence(ssl_opt) then
		sequence so = default_sslOptions
		integer ncopy = length(ssl_opt)
		if ncopy > length(so) then
			ncopy = length(so)
		end if
		for i = 1 to ncopy do
			so[i] = ssl_opt[i]
		end for

		-- Fallback trustStore to bundled <eu_root>/lib/cacert.pem when verifying server cert
		object trust_val = so[SO_TRUSTSTORE]
		if so[SO_ENABLESERVERCERTAUTH] != 0
				and is_empty_opt_str(trust_val)
				and is_empty_opt_str(so[SO_CAPATH])
				and so[SO_DISABLEDEFAULTTRUSTSTORE] = 0 then
			sequence ca_path = find_ext_cacert()
			if length(ca_path) > 0 then
				trust_val = ca_path
			end if
		end if

		ptr_ssl_trust   = alloc_opt_cstr(trust_val)
		ptr_ssl_key     = alloc_opt_cstr(so[SO_KEYSTORE])
		ptr_ssl_priv    = alloc_opt_cstr(so[SO_PRIVATEKEY])
		ptr_ssl_priv_pw = alloc_opt_cstr(so[SO_PRIVATEKEYPASSWORD])
		ptr_ssl_ciphers = alloc_opt_cstr(so[SO_ENABLEDCIPHERSUITES])
		ptr_ssl_capath  = alloc_opt_cstr(so[SO_CAPATH])

		integer protos_len = so[SO_PROTOS_LEN]
		if sequence(so[SO_PROTOS]) then
			protos_len = length(so[SO_PROTOS])
			if protos_len > 0 then
				ptr_ssl_protos = allocate_data(protos_len)
				poke(ptr_ssl_protos, so[SO_PROTOS])
			end if
		elsif atom(so[SO_PROTOS]) then
			ptr_ssl_protos = so[SO_PROTOS]
		end if

		atom err_cb  = 0
		atom err_ctx = 0
		atom psk_cb  = 0
		atom psk_ctx = 0
		if atom(so[SO_SSL_ERROR_CB]) then err_cb = so[SO_SSL_ERROR_CB] end if
		if atom(so[SO_SSL_ERROR_CONTEXT]) then err_ctx = so[SO_SSL_ERROR_CONTEXT] end if
		if atom(so[SO_SSL_PSK_CB]) then psk_cb = so[SO_SSL_PSK_CB] end if
		if atom(so[SO_SSL_PSK_CONTEXT]) then psk_ctx = so[SO_SSL_PSK_CONTEXT] end if

		-- Build MQTTClient_SSLOptions ("MQTS", verified against Paho C 1.3.14)
		ifdef BITS64 then
			ptr_ssl = allocate_data(128)
			mem_set(ptr_ssl, 0, 128)
			poke(ptr_ssl, "MQTS")
			poke4(ptr_ssl + 4,   so[SO_STRUCT_VERSION])
			poke8(ptr_ssl + 8,   ptr_ssl_trust)
			poke8(ptr_ssl + 16,  ptr_ssl_key)
			poke8(ptr_ssl + 24,  ptr_ssl_priv)
			poke8(ptr_ssl + 32,  ptr_ssl_priv_pw)
			poke8(ptr_ssl + 40,  ptr_ssl_ciphers)
			poke4(ptr_ssl + 48,  so[SO_ENABLESERVERCERTAUTH])
			poke4(ptr_ssl + 52,  so[SO_SSLVERSION])
			poke4(ptr_ssl + 56,  so[SO_VERIFY])
			poke8(ptr_ssl + 64,  ptr_ssl_capath)
			poke8(ptr_ssl + 72,  err_cb)
			poke8(ptr_ssl + 80,  err_ctx)
			poke8(ptr_ssl + 88,  psk_cb)
			poke8(ptr_ssl + 96,  psk_ctx)
			poke4(ptr_ssl + 104, so[SO_DISABLEDEFAULTTRUSTSTORE])
			poke8(ptr_ssl + 112, ptr_ssl_protos)
			poke4(ptr_ssl + 120, protos_len)
		elsedef
			ptr_ssl = allocate_data(72)
			mem_set(ptr_ssl, 0, 72)
			poke(ptr_ssl, "MQTS")
			poke4(ptr_ssl + 4,  so[SO_STRUCT_VERSION])
			poke4(ptr_ssl + 8,  ptr_ssl_trust)
			poke4(ptr_ssl + 12, ptr_ssl_key)
			poke4(ptr_ssl + 16, ptr_ssl_priv)
			poke4(ptr_ssl + 20, ptr_ssl_priv_pw)
			poke4(ptr_ssl + 24, ptr_ssl_ciphers)
			poke4(ptr_ssl + 28, so[SO_ENABLESERVERCERTAUTH])
			poke4(ptr_ssl + 32, so[SO_SSLVERSION])
			poke4(ptr_ssl + 36, so[SO_VERIFY])
			poke4(ptr_ssl + 40, ptr_ssl_capath)
			poke4(ptr_ssl + 44, err_cb)
			poke4(ptr_ssl + 48, err_ctx)
			poke4(ptr_ssl + 52, psk_cb)
			poke4(ptr_ssl + 56, psk_ctx)
			poke4(ptr_ssl + 60, so[SO_DISABLEDEFAULTTRUSTSTORE])
			poke4(ptr_ssl + 64, ptr_ssl_protos)
			poke4(ptr_ssl + 68, protos_len)
		end ifdef

		options[CO_SSL] = ptr_ssl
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
	if ptr_ssl_trust != NULL then free(ptr_ssl_trust) end if
	if ptr_ssl_key != NULL then free(ptr_ssl_key) end if
	if ptr_ssl_priv != NULL then free(ptr_ssl_priv) end if
	if ptr_ssl_priv_pw != NULL then free(ptr_ssl_priv_pw) end if
	if ptr_ssl_ciphers != NULL then free(ptr_ssl_ciphers) end if
	if ptr_ssl_capath != NULL then free(ptr_ssl_capath) end if
	if sequence(ssl_opt) and length(ssl_opt) >= SO_PROTOS and sequence(ssl_opt[SO_PROTOS]) and ptr_ssl_protos != NULL then
		free(ptr_ssl_protos)
	end if
	if ptr_ssl != NULL then free(ptr_ssl) end if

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
		register_client_meta(ret, is_tls_uri(server_uri))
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
		atom old_ctx = take_client_ctx(hndl)
		if old_ctx != NULL then
			free(old_ctx)
		end if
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

--**
-- Register asynchronous callbacks with an explicit user context (`atom`).
--
-- Thread-safety contract:
-- Callbacks execute on Paho's internal background C thread (auto-attached by
-- Threaded Euphoria). User callbacks MUST communicate state ONLY through
-- `chan_send()`, `thread_send()`, `shared_*`, or `mutex_*`, and MUST NOT
-- mutate ordinary module globals.
--
-- Call this function BEFORE `MQTTClient_connect()`.
--
-- Callback signatures (when `has_user_ctx = 1`):
-- - `function on_message(atom user_ctx, sequence topic, sequence message)` -> return `1`
-- - `procedure on_delivery(atom user_ctx, integer token)`
-- - `procedure on_lost(atom user_ctx, sequence cause)`
--
-- Pass `-1` for any callback you do not wish to register.
function install_callbacks(atom hndl, integer has_user_ctx, atom user_context, integer rid_messageArrived, integer rid_deliveryComplete, integer rid_connectionLost)
	if rid_messageArrived < 0 and rid_deliveryComplete < 0 and rid_connectionLost < 0 then
		atom ret = c_func(xMQTTClient_setCallbacks, {hndl, NULL, NULL, NULL, NULL})
		if ret = MQTTCLIENT_SUCCESS then
			atom old_ctx = replace_client_ctx(hndl, NULL)
			if old_ctx != NULL then
				free(old_ctx)
			end if
		end if
		return ret
	end if

	atom ma = NULL
	atom dc = NULL
	atom cl = NULL

	mutex_lock(g_cb_mtx)
	if rid_messageArrived >= 0 then
		if cb_messageArrived = 0 then
			cb_messageArrived = make_callback(routine_id("messageArrived_dispatcher"))
		end if
		ma = cb_messageArrived
	end if
	if rid_deliveryComplete >= 0 then
		if cb_deliveryComplete = 0 then
			cb_deliveryComplete = make_callback(routine_id("deliveryComplete_dispatcher"))
		end if
		dc = cb_deliveryComplete
	end if
	if rid_connectionLost >= 0 then
		if cb_connectionLost = 0 then
			cb_connectionLost = make_callback(routine_id("connectionLost_dispatcher"))
		end if
		cl = cb_connectionLost
	end if
	mutex_unlock(g_cb_mtx)

	atom ptr_context = allocate_data(CB_CTX_SIZE)
	mem_set(ptr_context, 0, CB_CTX_SIZE)
	poke_address(ptr_context + CB_OFF_HNDL, hndl)
	poke4(ptr_context + CB_OFF_RID_MA, rid_messageArrived)
	poke4(ptr_context + CB_OFF_RID_DC, rid_deliveryComplete)
	poke4(ptr_context + CB_OFF_RID_CL, rid_connectionLost)
	poke4(ptr_context + CB_OFF_HAS_USER_CTX, has_user_ctx)
	poke_address(ptr_context + CB_OFF_USER_CTX, user_context)

	atom ret = c_func(xMQTTClient_setCallbacks, {hndl, ptr_context, cl, ma, dc})
	if ret = MQTTCLIENT_SUCCESS then
		atom old_ctx = replace_client_ctx(hndl, ptr_context)
		if old_ctx != NULL then
			free(old_ctx)
		end if
	else
		free(ptr_context)
	end if
	return ret
end function

--**
-- Register asynchronous callbacks with an explicit user context (`atom`).
--
-- Thread-safety & Paho C contract:
-- - Callbacks execute on Paho's internal background C thread (auto-attached by
--   Threaded Euphoria). User callbacks MUST communicate state ONLY through
--   `chan_send()`, `thread_send()`, `shared_*`, or `mutex_*`, and MUST NOT
--   mutate ordinary module globals.
-- - `rid_messageArrived` MUST be `>= 0` when installing callbacks (Paho C
--   returns `MQTTCLIENT_FAILURE` if `messageArrived` is `NULL`).
-- - Once any client connects with `MQTTClient_setCallbacks*()`, Paho C runs
--   a process-global background thread and `MQTTClient_receive()` returns `-1`
--   for all clients in the same process. Do not mix sync receive and async
--   callbacks in the same process.
-- - Call this function BEFORE `MQTTClient_connect()`.
--
-- Callback signatures:
-- - `function on_message(atom user_ctx, sequence topic, sequence message)` -> return `1`
-- - `procedure on_delivery(atom user_ctx, integer token)`
-- - `procedure on_lost(atom user_ctx, sequence cause)`
--
-- Pass `-1` for `rid_deliveryComplete` or `rid_connectionLost` to omit them.
-- Pass `-1` for all three callbacks to clear them.
public function MQTTClient_setCallbacksWithContext(atom hndl, atom user_context, integer rid_messageArrived = -1, integer rid_deliveryComplete = -1, integer rid_connectionLost = -1)
	return install_callbacks(hndl, 1, user_context, rid_messageArrived, rid_deliveryComplete, rid_connectionLost)
end function

--**
-- Register asynchronous callbacks (`messageArrived`, `deliveryComplete`,
-- `connectionLost`) on a client handle.
--
-- Thread-safety & Paho C contract:
-- - Callbacks execute on Paho's internal background C thread (auto-attached by
--   Threaded Euphoria). User callbacks MUST communicate state ONLY through
--   `chan_send()`, `thread_send()`, `shared_*`, or `mutex_*`, and MUST NOT
--   mutate ordinary module globals.
-- - `rid_messageArrived` MUST be `>= 0` when installing callbacks (Paho C
--   returns `MQTTCLIENT_FAILURE` if `messageArrived` is `NULL`).
-- - Once any client connects with `MQTTClient_setCallbacks*()`, Paho C runs
--   a process-global background thread and `MQTTClient_receive()` returns `-1`
--   for all clients in the same process.
-- - Call this function BEFORE `MQTTClient_connect()`.
--
-- Callback signatures:
-- - `function on_message(sequence topic, sequence message)` -> return `1`
-- - `procedure on_delivery(integer token)`
-- - `procedure on_lost(sequence cause)`
--
-- Pass `-1` for `rid_deliveryComplete` or `rid_connectionLost` to omit them.
-- Pass `-1` for all three callbacks to clear them.
public function MQTTClient_setCallbacks(atom hndl, integer rid_messageArrived = -1, integer rid_deliveryComplete = -1, integer rid_connectionLost = -1)
	return install_callbacks(hndl, 0, NULL, rid_messageArrived, rid_deliveryComplete, rid_connectionLost)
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
