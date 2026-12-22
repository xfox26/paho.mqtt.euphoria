# eu-mqtt (paho.mqtt.euphoria) — API Reference

> Auto-generated from `--**` docstrings in `include/ext/mqtt/` by `gen_ext_docs.py`.

## Modules

- [`loader.e`](#loadere) — 9 routines, 0 constants
- [`mqtt.e`](#mqtte) — entrypoint / re-exports
- [`mqtt_threaded.e`](#mqtt_threadede) — 10 routines, 16 constants
- [`paho_mqtt.e`](#paho_mqtte) — 24 routines, 95 constants

## `loader.e`

**Utility / Loader Layer** (`namespace mqtt_loader`) — Zero-config native
library loader for `paho.mqtt.euphoria`.

Search order (never calls `SetDllDirectoryW`):
1. `<eu_root>/lib/<name>` (Bundle zero-config, relative to executable)
2. `$EUDIR/lib/<name>` (explicit `EUDIR` environment variable)
3. `./lib/<name>` (local repository / development checkout)
4. `<name>` (OS standard library search path)

Prioritizes TLS-enabled `paho-mqtt3cs` (`libpaho-mqtt3cs.so` /
`paho-mqtt3cs.dll`) with an optional non-TLS fallback to `paho-mqtt3c`.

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

## `mqtt.e`

Umbrella public entrypoint for `paho.mqtt.euphoria` (`eu-mqtt`).
Re-exports all three modules so a single `include ext/mqtt/mqtt.e` provides
both the simple channel-based API and the full Eclipse Paho MQTT C API.

### API Layers Overview

| Layer | Include / Namespace | Style & Best For | Key API |
| :--- | :--- | :--- | :--- |
| **Layer 1 — Simple / Threaded** | `ext/mqtt/mqtt.e` (or `ext/mqtt/mqtt_threaded.e`), `namespace mqtt_threaded` | Recommended default. Channel-driven (`std/thread.e`), zero raw structs/pointers, works directly with `chan_select()` alongside timers, multiple brokers, or `eu-lvgl`. | `mqtt_open`, `mqtt_sub`, `mqtt_unsub`, `mqtt_pub`, `mqtt_wait`, `mqtt_recv`, `mqtt_is_connected`, `mqtt_msg_chan`, `mqtt_event_chan`, `mqtt_close` |
| **Layer 2a — Complete Synchronous** | `ext/mqtt/paho_mqtt.e`, `namespace MQTT` | Deterministic single-threaded polling (no Paho background thread). Full access to `CO_*` connect options, LWT, disk persistence, failover URIs, `SSLOptions`, and trace callback. | `MQTTClient_create`, `MQTTClient_connect`, `MQTTClient_publish`, `MQTTClient_receive`, `MQTTClient_yield`, `MQTTClient_subscribeMany`, `MQTTClient_waitForCompletion` |
| **Layer 2b — Complete Async Callbacks** | `ext/mqtt/paho_mqtt.e`, `namespace MQTT` | Low-level raw callbacks invoked on Paho's internal C thread (auto-attached by Threaded Euphoria) with custom C-heap context pointers. | `MQTTClient_setCallbacks`, `MQTTClient_setCallbacksWithContext`, `default_sslOptions`, `MA_*` |
| **Utility — Loader** | `ext/mqtt/loader.e`, `namespace mqtt_loader` | Zero-config shared-library resolution (`paho-mqtt3cs` with `paho-mqtt3c` fallback), bundled `cacert.pem` lookup, and 32/64-bit FFI helpers. | `load_paho_mqtt_library`, `get_paho_mqtt_dll`, `paho_has_ssl`, `paho_loaded_library`, `find_ext_cacert`, `c_sym`, `peek_address`, `poke_address` |

> **Important:** Do **not** mix synchronous `MQTTClient_receive()` (Layer 2a)
> with active callback clients (`mqtt_open()` in Layer 1 or
> `MQTTClient_setCallbacks*()` in Layer 2b) in the same OS process. Once any
> client connects with callbacks enabled, Paho C runs a process-global
> background thread and `MQTTClient_receive()` returns `-1`.

## `mqtt_threaded.e`

**Layer 1 — Simple / Threaded API** (`namespace mqtt_threaded`) — High-level,
channel-based MQTT client built on Eclipse Paho MQTT C (`paho-mqtt3cs`) and
Threaded Euphoria `std/thread.e` channels.

Recommended for most applications:
- No raw C structs, pointers, or polling loops.
- Direct `chan_select()` integration via `mqtt_msg_chan(c)` and
  `mqtt_event_chan(c)` alongside timers, multiple brokers, or `eu-lvgl`.
- Deadlock-free, race-free shutdown in `mqtt_close(c)` (`[RISK-020]`).
- For low-level control, LWT structs, disk persistence, trace callbacks, or
  deterministic single-threaded `MQTTClient_receive()`, see `paho_mqtt.e`
  (Layer 2).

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

**Layer 2 — Complete API (Synchronous & Raw Async Callbacks)** (`namespace MQTT`)
— Full Eclipse Paho MQTT C (`paho-mqtt3cs`) wrapper exposing all
`MQTTClient_*` functions, `MQTTClient_connectOptions` (`CO_*`),
`MQTTClient_SSLOptions` (`SO_*`), Last Will (`WL_*`), persistence, tracing,
and raw foreign-thread callbacks.

Two operating modes (do **not** mix in the same OS process):
- **Synchronous mode (Layer 2a):** do **not** call `MQTTClient_setCallbacks*()`.
  No background thread is spawned; call `MQTTClient_receive()` /
  `MQTTClient_yield()` on the owning thread.
- **Raw async callback mode (Layer 2b):** call `MQTTClient_setCallbacks()` or
  `MQTTClient_setCallbacksWithContext()` **before** `MQTTClient_connect()`.
  Callbacks execute on Paho's background C thread (auto-attached by Threaded
  Euphoria) and MUST communicate state only via `chan_send()`,
  `chan_try_send()`, `thread_send()`, `shared_*`, or `mutex_*`.

All timeout parameters in this wrapper are specified in **seconds**
(fractional values such as `0.05` for 50 ms are supported) and converted to
milliseconds internally. For the simpler channel-driven API, use
`mqtt_threaded.e` (Layer 1).

### Constants

| Name | Description |
| :--- | :--- |
| `default_connectOptions` | Default connection options sequence indexed by `CO_*`. |
| `default_willOptions` | Default Last Will and Testament options `{topic, message, retained, qos}` indexed by `WL_*`. |
| `MQTT_SSL_VERSION_DEFAULT` | Negotiate highest mutually supported TLS version (`0`). |
| `MQTT_SSL_VERSION_TLS_1_0` | Force TLS 1.0 (`1`, legacy; avoid unless required). |
| `MQTT_SSL_VERSION_TLS_1_1` | Force TLS 1.1 (`2`, legacy; avoid unless required). |
| `MQTT_SSL_VERSION_TLS_1_2` | Minimum/select TLS 1.2 (`3`, OpenSSL may negotiate TLS 1.3 when available). |
| `default_sslOptions` | Default TLS/SSL options sequence (struct_version = 5, `enableServerCertAuth = 1`) indexed by `SO_*`. |
| `MQTTCLIENT_RECEIVE_TIMEOUT` | Returned by `MQTTClient_receive()` when no message arrived before timeout (`1`). |
| `MQTTCLIENT_SUCCESS` | Operation completed successfully (`0`). |
| `MQTTCLIENT_FAILURE` | Generic failure code (`-1`). |
| `MQTTCLIENT_PERSISTENCE_ERROR` | Persistence layer read/write error (`-2`). |
| `MQTTCLIENT_DISCONNECTED` | Client is disconnected from the broker (`-3`). |
| `MQTTCLIENT_MAX_MESSAGES_INFLIGHT` | Maximum number of in-flight messages reached (`-4`). |
| `MQTTCLIENT_BAD_UTF8_STRING` | Invalid UTF-8 string supplied (`-5`). |
| `MQTTCLIENT_NULL_PARAMETER` | Required parameter was `NULL` (`-6`). |
| `MQTTCLIENT_TOPICNAME_TRUNCATED` | Received topic name was truncated (`-7`). |
| `MQTTCLIENT_BAD_STRUCTURE` | Invalid option struct eyecatcher or `struct_version` (`-8`). |
| `MQTTCLIENT_BAD_QOS` | QoS value outside `0..2` (`-9`). |
| `MQTTCLIENT_SSL_NOT_SUPPORTED` | Loaded Paho library does not support TLS (`paho-mqtt3c` instead of `paho-mqtt3cs`) (`-10`). |
| `MQTTCLIENT_BAD_MQTT_VERSION` | Unsupported MQTT protocol version requested (`-11`). |
| `MQTTCLIENT_BAD_PROTOCOL` | Unsupported URI scheme/protocol (`-14`). |
| `MQTTCLIENT_BAD_MQTT_OPTION` | Option not applicable to the negotiated MQTT version (`-15`). |
| `MQTTCLIENT_WRONG_MQTT_VERSION` | API call incompatible with the configured MQTT version (`-16`). |
| `MQTT_BAD_SUBSCRIBE` | Broker rejected subscription request (`0x80`). |
| `MQTTVERSION_DEFAULT` | Try MQTT 3.1.1 first, falling back to 3.1 (`0`). |
| `MQTTVERSION_3_1` | Force MQTT 3.1 (`3`). |
| `MQTTVERSION_3_1_1` | Force MQTT 3.1.1 (`4`). |
| `MQTTVERSION_5` | MQTT 5.0 (`5`). |
| `MQTTCLIENT_PERSISTENCE_DEFAULT` | File-system persistence in current dir or `persistence_context` path (`0`). |
| `MQTTCLIENT_PERSISTENCE_NONE` | In-memory / no persistence (`1`). |
| `MQTTCLIENT_PERSISTENCE_USER` | Custom user-supplied persistence callbacks (`2`). |
| `CO_STRUCT_VERSION` | Connect options struct version (`integer`, default `6`). |
| `CO_KEEPALIVEINTERVAL` | Keep-alive ping interval in seconds (`integer`, default `60`). |
| `CO_CLEANSESSION` | Clean session flag (`0`/`1`, default `1`). |
| `CO_RELIABLE` | One in-flight message at a time when `1` (`0`/`1`, default `1`). |
| `CO_WILL` | Optional LWT options sequence indexed by `WL_*`, or `NULL`. |
| `CO_USERNAME` | Broker username string (`""` or `NULL` omits field). |
| `CO_PASSWORD` | Broker password string (`""` or `NULL` omits field). |
| `CO_CONNECTTIMEOUT` | Connection timeout in seconds (`integer`, default `30`). |
| `CO_RETRYINTERVAL` | QoS retry interval in seconds (`integer`, default `0`). |
| `CO_SSL` | Optional TLS options sequence indexed by `SO_*`, or `NULL` (auto-defaults for `ssl://`/`wss://`). |
| `CO_SERVERURICOUNT` | Number of entries in `CO_SERVERURIS` (populated automatically when sequence passed). |
| `CO_SERVERURIS` | Sequence of failover broker URI strings, or `NULL`. |
| `CO_MQTTVERSION` | Protocol version (`MQTTVERSION_*`, default `0`). |
| `CO_SERVERURI_RETURNED` | Output pointer field for connected server URI (internal). |
| `CO_MQTTVERSION_RETURNED` | Output field for negotiated MQTT version (internal). |
| `CO_SESSIONPRESENT_RETURNED` | Output field for session-present flag (internal). |
| `CO_LEN` | Binary password length (when using `CO_DATA`). |
| `CO_DATA` | Optional binary password pointer (`NULL` when unused). |
| `CO_MAXINFLIGHTMESSAGES` | Maximum in-flight messages (`-1` uses Paho default). |
| `CO_CLEANSTART` | MQTT 5 clean start flag (`0`/`1`, default `0`). |
| `WL_TOPIC` | LWT topic string (or `NULL`). |
| `WL_MESSAGE` | LWT payload string (or `NULL`). |
| `WL_RETAINED` | Retain flag for LWT message (`0` or `1`, default `0`). |
| `WL_QOS` | QoS level for LWT message (`0`, `1`, or `2`, default `0`). |
| `SO_STRUCT_VERSION` | SSL options struct version (`integer`, default `5`). |
| `SO_TRUSTSTORE` | Path to PEM CA bundle file (`NULL` falls back to `find_ext_cacert()` when verifying). |
| `SO_KEYSTORE` | Path to PEM client certificate chain file (for mutual TLS). |
| `SO_PRIVATEKEY` | Path to PEM client private key file (if separate from `SO_KEYSTORE`). |
| `SO_PRIVATEKEYPASSWORD` | Passphrase string for encrypted `SO_PRIVATEKEY`. |
| `SO_ENABLEDCIPHERSUITES` | OpenSSL cipher list string (`NULL` uses OpenSSL default). |
| `SO_ENABLESERVERCERTAUTH` | Verify server certificate chain (`1` = yes [default], `0` = skip). |
| `SO_SSLVERSION` | TLS version constant (`MQTT_SSL_VERSION_*`, default `0`). |
| `SO_VERIFY` | Post-connect hostname check via `X509_check_host()` (`0` or `1`; match DNS SAN, not raw IP). |
| `SO_CAPATH` | Directory containing hashed PEM CA certificates (or `NULL`). |
| `SO_SSL_ERROR_CB` | Optional C function pointer for OpenSSL `ERR_print_errors_cb`. |
| `SO_SSL_ERROR_CONTEXT` | User context pointer passed to `SO_SSL_ERROR_CB`. |
| `SO_SSL_PSK_CB` | Optional C function pointer for TLS-PSK client callback. |
| `SO_SSL_PSK_CONTEXT` | User context pointer passed to `SO_SSL_PSK_CB`. |
| `SO_DISABLEDEFAULTTRUSTSTORE` | Disable OpenSSL default system CA store (`0` or `1`, default `0`). |
| `SO_PROTOS` | ALPN wire-format protocol list (byte sequence or raw pointer, or `NULL`). |
| `SO_PROTOS_LEN` | Byte length of `SO_PROTOS` (computed automatically if sequence passed). |
| `MA_PAYLOADLEN` | Payload length in bytes (`integer`). |
| `MA_PAYLOAD` | Payload byte sequence / string (binary-safe, preserves embedded `\0`). |
| `MA_QOS` | Message QoS level (`0`, `1`, or `2`). |
| `MA_RETAINED` | Retained flag (`0` or `1`). |
| `MA_DUP` | Duplicate delivery flag (`0` or `1`). |
| `MA_MSGID` | MQTT message identifier (`integer`). |
| `MA_PROPERTY_COUNT` | MQTT 5 property count (`integer`). |
| `MA_PROPERTY_MAX_COUNT` | MQTT 5 property array capacity (`integer`). |
| `MA_PROPERTY_LENGTH` | MQTT 5 encoded property length (`integer`). |
| `MA_PROPERTY_ARRAY` | Always `NULL` (`0`) after dispatch because Paho frees the buffer prior to callback. |
| `RE_TOPICNAME` | Topic string (binary-length aware). |
| `RE_MESSAGE` | Payload byte sequence / string (preserves embedded `\0`). |
| `RE_QOS` | Message QoS level (`0`, `1`, or `2`). |
| `RE_RETAINED` | Retained flag (`0` or `1`). |
| `RE_DUP` | Duplicate delivery flag (`0` or `1`). |
| `RE_MSGID` | MQTT message identifier (`integer`). |
| `MQTTCLIENT_TRACE_MAXIMUM` | Most verbose trace level (`1`). |
| `MQTTCLIENT_TRACE_MEDIUM` | Medium verbosity trace (`2`). |
| `MQTTCLIENT_TRACE_MINIMUM` | Minimal trace output (`3`). |
| `MQTTCLIENT_TRACE_PROTOCOL` | MQTT protocol packet and TLS handshake trace (`4`). |
| `MQTTCLIENT_TRACE_ERROR` | Errors only (`5`). |
| `MQTTCLIENT_TRACE_SEVERE` | Severe errors only (`6`). |
| `MQTTCLIENT_TRACE_FATAL` | Fatal errors only (`7`). |

### Routines

#### `MQTTClient_connect`

```euphoria
public function MQTTClient_connect(atom hndl, sequence options = default_connectOptions)
```

Connect a client handle to its configured MQTT broker.

Supports credentials (`CO_USERNAME`, `CO_PASSWORD`), Last Will (`CO_WILL`),
failover broker URIs (`CO_SERVERURIS`), and TLS/SSL (`CO_SSL`). When
connecting to `ssl://`, `wss://`, or `mqtts://` with `CO_SSL = NULL`,
`default_sslOptions` is applied automatically and `SO_TRUSTSTORE` falls back
to `find_ext_cacert()` (`<eu_root>/lib/cacert.pem`).

Parameters:
- `hndl`: client handle returned by `MQTTClient_create()`.
- `options`: sequence indexed by `CO_*` (defaults to `default_connectOptions`).

Returns:
`MQTTCLIENT_SUCCESS` (`0`) on success, or a negative `MQTTCLIENT_*` error code.

#### `MQTTClient_create`

```euphoria
public function MQTTClient_create(sequence server_uri, sequence client_id, atom persistence_type = MQTTCLIENT_PERSISTENCE_NONE, object persistence_context = NULL)
```

Create a new Eclipse Paho MQTT client handle. Automatically invokes
`MQTTClient_global_init()` if not yet initialized.

Parameters:
- `server_uri`: broker URI (`tcp://host:1883`, `ssl://host:8883`, `ws://...`, `wss://...`).
- `client_id`: unique MQTT client identifier string.
- `persistence_type`: `MQTTCLIENT_PERSISTENCE_NONE` (default), `MQTTCLIENT_PERSISTENCE_DEFAULT`, or `MQTTCLIENT_PERSISTENCE_USER`.
- `persistence_context`: directory path string when using `MQTTCLIENT_PERSISTENCE_DEFAULT`, or `NULL` (current directory).

Returns:
Positive client handle (`atom`) on success, or a negative `MQTTCLIENT_*` error code.

#### `MQTTClient_destroy`

```euphoria
public procedure MQTTClient_destroy(atom hndl)
```

Destroy a client handle and release its associated C-heap callback context.
Safe no-op when `hndl = NULL`. Call `MQTTClient_disconnect()` first.

#### `MQTTClient_disconnect`

```euphoria
public function MQTTClient_disconnect(atom hndl, atom timeout)
```

Gracefully disconnect `hndl` from the broker, waiting up to `timeout`
seconds for in-flight acknowledgements to finish.

Parameters:
- `hndl`: client handle.
- `timeout`: timeout in **seconds** (fractional values allowed; converted to ms).

Returns:
`MQTTCLIENT_SUCCESS` (`0`) or a negative `MQTTCLIENT_*` error code.

#### `MQTTClient_free`

```euphoria
public procedure MQTTClient_free(atom pointer)
```

Free memory allocated internally by Paho C (such as `topicName` or token
arrays). Safe no-op when `pointer = NULL`.

#### `MQTTClient_freeMessage`

```euphoria
public procedure MQTTClient_freeMessage(atom ptr_msg)
```

Free an `MQTTClient_message` struct allocated by Paho C (including its
payload and MQTT 5 properties). Safe no-op when `ptr_msg = NULL`.

#### `MQTTClient_getPendingDeliveryTokens`

```euphoria
public function MQTTClient_getPendingDeliveryTokens(atom hndl)
```

Retrieve a list of pending QoS 1/2 delivery tokens for `hndl`.

Returns:
A sequence of integer delivery tokens (empty `{}` if none are pending), or
a negative `MQTTCLIENT_*` error code on failure.

#### `MQTTClient_getVersionInfo`

```euphoria
public function MQTTClient_getVersionInfo()
```

Return build and library version metadata from the loaded Paho MQTT C shared
library (including OpenSSL version when `paho-mqtt3cs` is loaded).

Returns:
A sequence of `{name, value}` string pairs.

#### `MQTTClient_global_init`

```euphoria
public procedure MQTTClient_global_init(atom do_open_ssl = -1)
```

Thread-safe, idempotent global initialization of the Paho MQTT C library.
Protected by a process-global mutex and `shared_*` flag so concurrent calls
execute the underlying C initializer exactly once.

Parameters:
- `do_open_ssl`: `1` to initialize OpenSSL, `0` to skip, or `-1` (default) to
  auto-select `paho_has_ssl()`.

#### `MQTTClient_isGlobalInitialized`

```euphoria
public function MQTTClient_isGlobalInitialized()
```

Return `1` if `MQTTClient_global_init()` has completed, `0` otherwise.

#### `MQTTClient_isConnected`

```euphoria
public function MQTTClient_isConnected(atom hndl)
```

Return `1` if `hndl` is currently connected to a broker, `0` otherwise.

#### `MQTTClient_publish`

```euphoria
public function MQTTClient_publish(atom hndl, sequence topicName, sequence payload, atom qos, atom retained)
```

Publish a text or binary message payload to `topicName`.

Parameters:
- `hndl`: connected client handle.
- `topicName`: MQTT topic string.
- `payload`: byte sequence / string (empty `""` clears retained messages).
- `qos`: Quality of Service (`0`, `1`, or `2`).
- `retained`: `1` to retain on the broker, `0` otherwise.

Returns:
`0` for QoS 0 success, a positive delivery token for QoS 1/2 (usable with
`MQTTClient_waitForCompletion()`), or a negative `MQTTCLIENT_*` error code.

#### `MQTTClient_receive`

```euphoria
public function MQTTClient_receive(atom hndl, atom timeout)
```

Synchronously wait up to `timeout` seconds for the next message, also
servicing keep-alive pings and protocol acknowledgements.

Parameters:
- `hndl`: connected client handle.
- `timeout`: wait time in **seconds** (fractional values such as `0.05` allowed).

Returns:
- A 6-element sequence `{topicName, message, qos, retained, dup, msgid}`
  indexed by `RE_*` when a message arrives;
- `MQTTCLIENT_RECEIVE_TIMEOUT` (`1`) on timeout;
- A negative `MQTTCLIENT_*` error code on failure (returns `-1` if any client
  in the same process has active async callbacks via `mqtt_open()` or
  `MQTTClient_setCallbacks*()`).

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

Register or clear a protocol trace callback invoked with
`procedure on_trace(atom level, sequence message)`.

Parameters:
- `rid_trace`: `routine_id()` of a trace handler procedure, or `-1` to disable.

#### `MQTTClient_setTraceLevel`

```euphoria
public procedure MQTTClient_setTraceLevel(integer level)
```

Set Paho MQTT C trace verbosity using an `MQTTCLIENT_TRACE_*` constant.

#### `MQTTClient_strerror`

```euphoria
public function MQTTClient_strerror(atom code)
```

Return a human-readable message for an `MQTTCLIENT_*` return code.
Does not free the static string returned by Paho C.

#### `MQTTClient_subscribe`

```euphoria
public function MQTTClient_subscribe(atom hndl, sequence topic, atom qos)
```

Subscribe `hndl` to a single MQTT topic filter (supports `+` and `#` wildcards).

Returns:
`MQTTCLIENT_SUCCESS` (`0`) or a negative `MQTTCLIENT_*` error code.

#### `MQTTClient_subscribeMany`

```euphoria
public function MQTTClient_subscribeMany(atom hndl, sequence topics)
```

Subscribe `hndl` to multiple topic filters in one packet.

Parameters:
- `hndl`: connected client handle.
- `topics`: sequence of `{topic_filter, qos}` pairs.

Returns:
`MQTTCLIENT_SUCCESS` (`0`) or a negative `MQTTCLIENT_*` error code.

#### `MQTTClient_unsubscribe`

```euphoria
public function MQTTClient_unsubscribe(atom hndl, sequence topic)
```

Unsubscribe `hndl` from a single MQTT topic filter.

Returns:
`MQTTCLIENT_SUCCESS` (`0`) or a negative `MQTTCLIENT_*` error code.

#### `MQTTClient_unsubscribeMany`

```euphoria
public function MQTTClient_unsubscribeMany(atom hndl, sequence topics)
```

Unsubscribe `hndl` from multiple topic filters in one packet.

Parameters:
- `hndl`: connected client handle.
- `topics`: sequence of topic filter strings.

Returns:
`MQTTCLIENT_SUCCESS` (`0`) or a negative `MQTTCLIENT_*` error code.

#### `MQTTClient_waitForCompletion`

```euphoria
public function MQTTClient_waitForCompletion(atom hndl, atom token, atom timeout)
```

Block up to `timeout` seconds until delivery of QoS 1/2 `token` completes.

Parameters:
- `hndl`: client handle.
- `token`: delivery token returned by `MQTTClient_publish()`.
- `timeout`: timeout in **seconds** (converted to ms internally).

Returns:
`MQTTCLIENT_SUCCESS` (`0`) or a negative `MQTTCLIENT_*` error code.

#### `MQTTClient_yield`

```euphoria
public procedure MQTTClient_yield()
```

Service keep-alive pings and protocol acknowledgements when operating in
synchronous mode without calling `MQTTClient_receive()`.
