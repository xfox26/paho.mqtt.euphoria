# eu-mqtt (paho.mqtt.euphoria) — API Reference

> Auto-generated from `--**` docstrings in `include/ext/mqtt/` by `gen_ext_docs.py`.

## Modules

- [`loader.e`](#loader) — 9 routines, 0 constants
- [`mqtt_threaded.e`](#mqtt-threaded) — 10 routines, 16 constants
- [`paho_mqtt.e`](#paho-mqtt) — 24 routines, 95 constants

## `loader.e`

### Routines

#### `load_ext_library`

```euphoria
public function load_ext_library(sequence candidates, sequence display_name)
```

Locate and load a shared library from `<eu_root>/lib/`, `$EUDIR/lib/`,
`./lib/`, or the OS standard loader search path.
Never calls `SetDllDirectoryW`.

Parameters:
- `candidates`: sequence of candidate library filenames in priority order.
- `display_name`: human-readable name for caller diagnostics.

Returns:
Shared library handle (`atom`), or `0` if not found.

#### `find_ext_cacert`

```euphoria
public function find_ext_cacert()
```

Locate a bundled `cacert.pem` CA certificate bundle under `<eu_root>/lib/`,
`$EUDIR/lib/`, or `./lib/`.

Returns:
Path string to `cacert.pem`, or `""` if not found.

#### `c_sym`

```euphoria
public function c_sym(sequence name)
```

Apply the `'+'` `cdecl` calling-convention prefix automatically on
Windows 32-bit builds (`[EINS-002]` / `[RISK-021]`).

#### `peek_address`

```euphoria
public function peek_address(atom ptr)
```

Read a pointer-width unsigned integer from raw memory address `ptr`.

#### `poke_address`

```euphoria
public procedure poke_address(atom ptr, atom val)
```

Write a pointer-width unsigned integer to raw memory address `ptr`.

#### `load_paho_mqtt_library`

```euphoria
public function load_paho_mqtt_library()
```

Load the Eclipse Paho MQTT C shared library, prioritizing TLS-enabled
`paho-mqtt3cs` with an optional non-TLS fallback to `paho-mqtt3c`.

Returns:
Shared library handle (`atom`), or `0` if neither library could be loaded.

#### `get_paho_mqtt_dll`

```euphoria
public function get_paho_mqtt_dll()
```

Return the cached Paho MQTT C shared library handle, aborting with a clear
diagnostic message if neither `paho-mqtt3cs` nor `paho-mqtt3c` is available.

#### `paho_loaded_library`

```euphoria
public function paho_loaded_library()
```

Return the filename or resolved path of the loaded Paho MQTT C library.

#### `paho_has_ssl`

```euphoria
public function paho_has_ssl()
```

Return `1` if the TLS-enabled `paho-mqtt3cs` library is loaded, `0` otherwise.

## `mqtt_threaded.e`

### Constants

| Name | Description |
| :--- | :--- |
| `MQ_HANDLE` | Paho `MQTTClient` handle (`atom`). |
| `MQ_MSG_CHAN` | Channel receiving message tuples `{topic, payload, qos, retained, dup, msgid}`. |
| `MQ_EVENT_CHAN` | Channel receiving event tuples `{"delivery", token}` or `{"lost", cause}`. |
| `MQ_CLOSING_FLAG` | Shared atomic flag set to `1` at the start of `mqtt_close()` (`[RISK-020]`). |
| `MQ_CTX_PTR` | C-heap callback context pointer freed on `mqtt_close()`. |
| `MQ_EXT_CHAN` | Optional external fan-in channel supplied via `"out_chan"` (`0` if unused). |
| `MQ_CLIENT_ID` | Client ID string copied for tagged fan-in events. |
| `MQ_EVT_KIND` | Event kind string: `"delivery"` or `"lost"`. |
| `MQ_EVT_DATA` | Event value: delivery token (`integer`) or disconnect cause (`sequence`). |
| `MQM_CLIENT_ID` | Client ID string of the receiving connection. |
| `MQM_TOPIC` | Topic string. |
| `MQM_PAYLOAD` | Payload byte sequence / string. |
| `MQM_QOS` | MQTT QoS level (`0`, `1`, or `2`). |
| `MQM_RETAINED` | Retained flag (`0` or `1`). |
| `MQM_DUP` | Duplicate delivery flag (`0` or `1`). |
| `MQM_MSGID` | MQTT message ID (`integer`). |

### Routines

#### `mqtt_open`

```euphoria
public function mqtt_open(sequence server_uri, sequence client_id, sequence opts = {})
```

Open a thread-safe, callback-driven MQTT client connection backed by
`std/thread.e` channels.

Parameters:
- `server_uri`: broker URI (`tcp://host:1883`, `ssl://host:8883`, `ws://...`, `wss://...`).
- `client_id`: unique MQTT client identifier string.
- `opts`: optional sequence of `{key, value}` pairs:
  - `"username"` (`sequence`): broker username.
  - `"password"` (`sequence`): broker password.
  - `"keepalive"` (`integer`): keep-alive interval in seconds (default `60`).
  - `"cleansession"` (`integer`): clean session flag (default `1`).
  - `"connect_timeout"` (`integer`): connect timeout in seconds (default `30`).
  - `"retry_interval"` (`integer`): retry interval in seconds (default `0`).
  - `"mqtt_version"` (`integer`): `MQTTVERSION_*` constant.
  - `"will"` (`sequence`): LWT `{topic, message, retained, qos}`.
  - `"ssl"` (`sequence`): full `MQTTClient_SSLOptions` sequence.
  - `"trust_store"` (`sequence`): PEM CA file path (auto-falls back to `cacert.pem` for TLS URIs).
  - `"verify_cert"` (`integer`): `SO_ENABLESERVERCERTAUTH` (`0` or `1`, default `1`).
  - `"verify_host"` (`integer`): `SO_VERIFY` hostname check (`0` or `1`, default `0`).
  - `"server_uris"` (`sequence`): list of failover broker URIs.
  - `"persistence"` (`integer`): `MQTTCLIENT_PERSISTENCE_*` (default `MQTTCLIENT_PERSISTENCE_NONE`).
  - `"persistence_dir"` (`object`): directory path string or `NULL`.
  - `"chan_cap"` (`integer`): capacity of message channel (default `256`).
  - `"event_cap"` (`integer`): capacity of event channel (default `64`).
  - `"out_chan"` (`atom`): optional external channel receiving `{client_id, topic, payload, qos, retained, dup, msgid}`.

Returns:
A client handle sequence on success, or a negative `MQTTCLIENT_*` error code (`atom`).

Note:
Because Paho C starts its process-global background thread when callbacks
are active, do not call synchronous `MQTTClient_receive()` in the same
process as `mqtt_open()`.

#### `mqtt_msg_chan`

```euphoria
public function mqtt_msg_chan(sequence c)
```

Return the message channel (`atom`) for direct use with `chan_select()`.

#### `mqtt_event_chan`

```euphoria
public function mqtt_event_chan(sequence c)
```

Return the event channel (`atom`) delivering `{"delivery", token}` and
`{"lost", cause}` events for direct use with `chan_select()`.

#### `mqtt_sub`

```euphoria
public function mqtt_sub(sequence c, sequence topic, integer qos = 0)
```

Subscribe to a topic filter (supports `+` and `#` wildcards).

#### `mqtt_unsub`

```euphoria
public function mqtt_unsub(sequence c, sequence topic)
```

Unsubscribe from a topic filter.

#### `mqtt_pub`

```euphoria
public function mqtt_pub(sequence c, sequence topic, sequence payload, integer qos = 0, integer retain = 0)
```

Publish a text or binary payload to `topic`.

Returns:
`0` for QoS 0 success, a positive delivery token for QoS 1/2, or a negative
`MQTTCLIENT_*` error code.

#### `mqtt_wait`

```euphoria
public function mqtt_wait(sequence c, atom token, atom timeout_sec = 5)
```

Wait up to `timeout_sec` seconds for a QoS 1/2 delivery token to complete.

#### `mqtt_is_connected`

```euphoria
public function mqtt_is_connected(sequence c)
```

Return `1` if the underlying client is currently connected, `0` otherwise.

#### `mqtt_recv`

```euphoria
public function mqtt_recv(sequence c, atom timeout_ms = -1)
```

Receive the next incoming message from the client's channel.

Parameters:
- `c`: client handle returned by `mqtt_open()`.
- `timeout_ms`: wait timeout in milliseconds:
  - `< 0` (default): block until a message arrives or the client closes.
  - `= 0`: non-blocking poll.
  - `> 0`: wait up to `timeout_ms` milliseconds.

Returns:
- `{topic, payload, qos, retained, dup, msgid}` (indexed by `RE_*`) on success;
- `0` on timeout / empty poll;
- `-1` if the client channel has been closed.

#### `mqtt_close`

```euphoria
public procedure mqtt_close(sequence c, atom timeout_sec = 2)
```

Safely disconnect and release all resources associated with `c` (`[RISK-020]`).

Shutdown order:
1. Set the shared closing flag so in-flight callbacks return immediately.
2. Close `msg_chan` and `event_chan` to unblock any blocked `chan_send()`.
3. Call `MQTTClient_disconnect()` and `MQTTClient_destroy()` so Paho's
   internal thread finishes before resources are freed.
4. Drain and destroy owned channels, shared flag, and C-heap context block.

An external channel supplied via `"out_chan"` is NOT closed or destroyed.

## `paho_mqtt.e`

### Constants

| Name | Description |
| :--- | :--- |
| `default_connectOptions` | — |
| `default_willOptions` | — |
| `MQTT_SSL_VERSION_DEFAULT` | — |
| `MQTT_SSL_VERSION_TLS_1_0` | — |
| `MQTT_SSL_VERSION_TLS_1_1` | — |
| `MQTT_SSL_VERSION_TLS_1_2` | — |
| `default_sslOptions` | — |
| `MQTTCLIENT_RECEIVE_TIMEOUT` | — |
| `MQTTCLIENT_SUCCESS` | — |
| `MQTTCLIENT_FAILURE` | — |
| `MQTTCLIENT_PERSISTENCE_ERROR` | — |
| `MQTTCLIENT_DISCONNECTED` | — |
| `MQTTCLIENT_MAX_MESSAGES_INFLIGHT` | — |
| `MQTTCLIENT_BAD_UTF8_STRING` | — |
| `MQTTCLIENT_NULL_PARAMETER` | — |
| `MQTTCLIENT_TOPICNAME_TRUNCATED` | — |
| `MQTTCLIENT_BAD_STRUCTURE` | — |
| `MQTTCLIENT_BAD_QOS` | — |
| `MQTTCLIENT_SSL_NOT_SUPPORTED` | — |
| `MQTTCLIENT_BAD_MQTT_VERSION` | — |
| `MQTTCLIENT_BAD_PROTOCOL` | — |
| `MQTTCLIENT_BAD_MQTT_OPTION` | — |
| `MQTTCLIENT_WRONG_MQTT_VERSION` | — |
| `MQTT_BAD_SUBSCRIBE` | — |
| `MQTTVERSION_DEFAULT` | — |
| `MQTTVERSION_3_1` | — |
| `MQTTVERSION_3_1_1` | — |
| `MQTTVERSION_5` | — |
| `MQTTCLIENT_PERSISTENCE_DEFAULT` | — |
| `MQTTCLIENT_PERSISTENCE_NONE` | — |
| `MQTTCLIENT_PERSISTENCE_USER` | — |
| `CO_STRUCT_VERSION` | — |
| `CO_KEEPALIVEINTERVAL` | — |
| `CO_CLEANSESSION` | — |
| `CO_RELIABLE` | — |
| `CO_WILL` | — |
| `CO_USERNAME` | — |
| `CO_PASSWORD` | — |
| `CO_CONNECTTIMEOUT` | — |
| `CO_RETRYINTERVAL` | — |
| `CO_SSL` | — |
| `CO_SERVERURICOUNT` | — |
| `CO_SERVERURIS` | — |
| `CO_MQTTVERSION` | — |
| `CO_SERVERURI_RETURNED` | — |
| `CO_MQTTVERSION_RETURNED` | — |
| `CO_SESSIONPRESENT_RETURNED` | — |
| `CO_LEN` | — |
| `CO_DATA` | — |
| `CO_MAXINFLIGHTMESSAGES` | — |
| `CO_CLEANSTART` | — |
| `WL_TOPIC` | — |
| `WL_MESSAGE` | — |
| `WL_RETAINED` | — |
| `WL_QOS` | — |
| `SO_STRUCT_VERSION` | — |
| `SO_TRUSTSTORE` | — |
| `SO_KEYSTORE` | — |
| `SO_PRIVATEKEY` | — |
| `SO_PRIVATEKEYPASSWORD` | — |
| `SO_ENABLEDCIPHERSUITES` | — |
| `SO_ENABLESERVERCERTAUTH` | — |
| `SO_SSLVERSION` | — |
| `SO_VERIFY` | — |
| `SO_CAPATH` | — |
| `SO_SSL_ERROR_CB` | — |
| `SO_SSL_ERROR_CONTEXT` | — |
| `SO_SSL_PSK_CB` | — |
| `SO_SSL_PSK_CONTEXT` | — |
| `SO_DISABLEDEFAULTTRUSTSTORE` | — |
| `SO_PROTOS` | — |
| `SO_PROTOS_LEN` | — |
| `MA_PAYLOADLEN` | — |
| `MA_PAYLOAD` | — |
| `MA_QOS` | — |
| `MA_RETAINED` | — |
| `MA_DUP` | — |
| `MA_MSGID` | — |
| `MA_PROPERTY_COUNT` | — |
| `MA_PROPERTY_MAX_COUNT` | — |
| `MA_PROPERTY_LENGTH` | — |
| `MA_PROPERTY_ARRAY` | — |
| `RE_TOPICNAME` | — |
| `RE_MESSAGE` | — |
| `RE_QOS` | — |
| `RE_RETAINED` | — |
| `RE_DUP` | — |
| `RE_MSGID` | — |
| `MQTTCLIENT_TRACE_MAXIMUM` | — |
| `MQTTCLIENT_TRACE_MEDIUM` | — |
| `MQTTCLIENT_TRACE_MINIMUM` | — |
| `MQTTCLIENT_TRACE_PROTOCOL` | — |
| `MQTTCLIENT_TRACE_ERROR` | — |
| `MQTTCLIENT_TRACE_SEVERE` | — |
| `MQTTCLIENT_TRACE_FATAL` | — |

### Routines

#### `MQTTClient_connect`

```euphoria
public function MQTTClient_connect(atom hndl, sequence options = default_connectOptions)
```

_No docstring provided._

#### `MQTTClient_create`

```euphoria
public function MQTTClient_create(sequence server_uri, sequence client_id, atom persistence_type = MQTTCLIENT_PERSISTENCE_NONE, object persistence_context = NULL)
```

_No docstring provided._

#### `MQTTClient_destroy`

```euphoria
public procedure MQTTClient_destroy(atom hndl)
```

_No docstring provided._

#### `MQTTClient_disconnect`

```euphoria
public function MQTTClient_disconnect(atom hndl, atom timeout)
```

_No docstring provided._

#### `MQTTClient_free`

```euphoria
public procedure MQTTClient_free(atom pointer)
```

_No docstring provided._

#### `MQTTClient_freeMessage`

```euphoria
public procedure MQTTClient_freeMessage(atom ptr_msg)
```

_No docstring provided._

#### `MQTTClient_getPendingDeliveryTokens`

```euphoria
public function MQTTClient_getPendingDeliveryTokens(atom hndl)
```

_No docstring provided._

#### `MQTTClient_getVersionInfo`

```euphoria
public function MQTTClient_getVersionInfo()
```

_No docstring provided._

#### `MQTTClient_global_init`

```euphoria
public procedure MQTTClient_global_init(atom do_open_ssl = -1)
```

_No docstring provided._

#### `MQTTClient_isGlobalInitialized`

```euphoria
public function MQTTClient_isGlobalInitialized()
```

_No docstring provided._

#### `MQTTClient_isConnected`

```euphoria
public function MQTTClient_isConnected(atom hndl)
```

_No docstring provided._

#### `MQTTClient_publish`

```euphoria
public function MQTTClient_publish(atom hndl, sequence topicName, sequence payload, atom qos, atom retained)
```

_No docstring provided._

#### `MQTTClient_receive`

```euphoria
public function MQTTClient_receive(atom hndl, atom timeout)
```

_No docstring provided._

#### `MQTTClient_setCallbacksWithContext`

```euphoria
public function MQTTClient_setCallbacksWithContext(atom hndl, atom user_context, integer rid_messageArrived = -1, integer rid_deliveryComplete = -1, integer rid_connectionLost = -1)
```

Register asynchronous callbacks with an explicit user context (`atom`).

Thread-safety & Paho C contract:
- Callbacks execute on Paho's internal background C thread (auto-attached by
  Threaded Euphoria). User callbacks MUST communicate state ONLY through
  `chan_send()`, `thread_send()`, `shared_*`, or `mutex_*`, and MUST NOT
  mutate ordinary module globals.
- `rid_messageArrived` MUST be `>= 0` when installing callbacks (Paho C
  returns `MQTTCLIENT_FAILURE` if `messageArrived` is `NULL`).
- Once any client connects with `MQTTClient_setCallbacks*()`, Paho C runs
  a process-global background thread and `MQTTClient_receive()` returns `-1`
  for all clients in the same process. Do not mix sync receive and async
  callbacks in the same process.
- Call this function BEFORE `MQTTClient_connect()`.

Callback signatures:
- `function on_message(atom user_ctx, sequence topic, sequence message)` -> return `1`
- `procedure on_delivery(atom user_ctx, integer token)`
- `procedure on_lost(atom user_ctx, sequence cause)`

Pass `-1` for `rid_deliveryComplete` or `rid_connectionLost` to omit them.
Pass `-1` for all three callbacks to clear them.

#### `MQTTClient_setCallbacks`

```euphoria
public function MQTTClient_setCallbacks(atom hndl, integer rid_messageArrived = -1, integer rid_deliveryComplete = -1, integer rid_connectionLost = -1)
```

Register asynchronous callbacks (`messageArrived`, `deliveryComplete`,
`connectionLost`) on a client handle.

Thread-safety & Paho C contract:
- Callbacks execute on Paho's internal background C thread (auto-attached by
  Threaded Euphoria). User callbacks MUST communicate state ONLY through
  `chan_send()`, `thread_send()`, `shared_*`, or `mutex_*`, and MUST NOT
  mutate ordinary module globals.
- `rid_messageArrived` MUST be `>= 0` when installing callbacks (Paho C
  returns `MQTTCLIENT_FAILURE` if `messageArrived` is `NULL`).
- Once any client connects with `MQTTClient_setCallbacks*()`, Paho C runs
  a process-global background thread and `MQTTClient_receive()` returns `-1`
  for all clients in the same process.
- Call this function BEFORE `MQTTClient_connect()`.

Callback signatures:
- `function on_message(sequence topic, sequence message)` -> return `1`
- `procedure on_delivery(integer token)`
- `procedure on_lost(sequence cause)`

Pass `-1` for `rid_deliveryComplete` or `rid_connectionLost` to omit them.
Pass `-1` for all three callbacks to clear them.

#### `MQTTClient_setTraceCallback`

```euphoria
public procedure MQTTClient_setTraceCallback(integer rid_trace)
```

_No docstring provided._

#### `MQTTClient_setTraceLevel`

```euphoria
public procedure MQTTClient_setTraceLevel(integer level)
```

_No docstring provided._

#### `MQTTClient_strerror`

```euphoria
public function MQTTClient_strerror(atom code)
```

_No docstring provided._

#### `MQTTClient_subscribe`

```euphoria
public function MQTTClient_subscribe(atom hndl, sequence topic, atom qos)
```

_No docstring provided._

#### `MQTTClient_subscribeMany`

```euphoria
public function MQTTClient_subscribeMany(atom hndl, sequence topics)
```

_No docstring provided._

#### `MQTTClient_unsubscribe`

```euphoria
public function MQTTClient_unsubscribe(atom hndl, sequence topic)
```

_No docstring provided._

#### `MQTTClient_unsubscribeMany`

```euphoria
public function MQTTClient_unsubscribeMany(atom hndl, sequence topics)
```

_No docstring provided._

#### `MQTTClient_waitForCompletion`

```euphoria
public function MQTTClient_waitForCompletion(atom hndl, atom token, atom timeout)
```

_No docstring provided._

#### `MQTTClient_yield`

```euphoria
public procedure MQTTClient_yield()
```

_No docstring provided._
