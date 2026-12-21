# Changelog

All notable changes to `paho.mqtt.euphoria` are documented in this file.

## [Unreleased]

### Phase 2 — `paho-mqtt3cs` TLS/SSL/WSS & Async Callbacks
- Re-enabled `MQTTClient_setCallbacks()` and added `MQTTClient_setCallbacksWithContext()` in `include/ext/mqtt/paho_mqtt.e` on top of Threaded Euphoria foreign-thread auto-attach:
  - Callback context (`{hndl, rid_ma, rid_dc, rid_cl, has_user_ctx, user_ctx}`) lives on the C heap so Paho's background thread never relies on Euphoria global snapshots.
  - Fixed pre-`0413c6e` bugs: `connectionLost_dispatcher` NULL/variable bug, `topicLen` handling, `MQTTClient_freeMessage()`/`MQTTClient_free()` always called before user callback, `MA_PROPERTY_ARRAY` cleared after free, cached `call_back()` trampolines, and `ptr_context` freed on replace/clear/`MQTTClient_destroy()`.
  - Wrapped `deliveryComplete_dispatcher` and `connectionLost_dispatcher` as functions returning `0` (required by `std/dll.e`'s `call_back()`).
  - Documented Paho C contracts: `messageArrived` is required when registering callbacks, and mixing sync `MQTTClient_receive()` with active async callback clients in the same process returns `-1`.
- Added full `MQTTClient_SSLOptions` support (`default_sslOptions`, `SO_*` enum, `MQTT_SSL_VERSION_*` constants, verified against Paho C 1.3.14 `sizeof`/`offsetof`: 128 bytes 64-bit, 72 bytes 32-bit).
- Integrated automatic `find_ext_cacert()` (`<eu_root>/lib/cacert.pem`) fallback for `trustStore` on `ssl://`/`wss://`/`mqtts://` URIs when `enableServerCertAuth = 1` and no explicit `trustStore`/`CApath` is supplied.
- Validated live against Mosquitto 2.0.21 + `libpaho-mqtt3cs.so` (1.3.14, OpenSSL 3.5.10): sync TCP, TLS explicit CA, TLS auto `cacert.pem`, bad CA rejection, `enableServerCertAuth=0`, async 200-message burst, binary payload with embedded `\0`, empty payload, `deliveryComplete`, `setCallbacksWithContext`, TLS async callbacks, and `connectionLost`.

### Phase 1 — Repository Reorganization, Licensing & Portable Loader
- Reorganized repository to the Threaded Euphoria Bundle layout (`SPEC_BUNDLE.md`):
  - Moved `paho-mqtt3c.e` to `include/ext/mqtt/paho_mqtt.e` (clean move, no compatibility alias).
  - Moved all 10 synchronous/trace/version examples to `demo/ext/mqtt/` and updated includes to `include ext/mqtt/paho_mqtt.e`.
  - Moved `paho-mqtt3c.dll` temporarily to `lib/paho-mqtt3c.dll` until `paho-mqtt3cs` releases are validated.
- Added `eu.cfg` (`-i include`) for zero-config local execution.
- Added `include/ext/mqtt/loader.e` based on `eu-ecosystem/LOADER_TEMPLATE.e`:
  - Canonical search order: `<eu_root>/lib/`, `$EUDIR/lib/`, `./lib/`, OS loader fallback.
  - Prioritizes TLS-enabled `paho-mqtt3cs` with fallback to `paho-mqtt3c`.
  - Includes `find_ext_cacert()`, `c_sym()` (Windows x86 `'+'` `cdecl` prefix), and pointer helpers (`peek_address` / `poke_address`).
  - Never calls `SetDllDirectoryW`.
- Centralized thread-safe, idempotent `MQTTClient_global_init()` in `paho_mqtt.e` (guarded by `mutex_create()` + `shared_create()`, defaulting SSL init flag to `paho_has_ssl()`). Added `MQTTClient_isGlobalInitialized()`.
- Replaced `C_HANDLE` with `C_POINTER` in `paho_mqtt.e` C bindings for compatibility with Threaded Euphoria 4.2 (`std/dll.e` no longer defines `C_HANDLE`).
- Added `LICENSE` (MIT), `THIRD_PARTY_NOTICES.txt` (Paho EDL 1.0, OpenSSL 3.5.0 Apache 2.0, Mozilla `cacert.pem` MPL 2.0), and `CHANGELOG.md`.
- Expanded `.gitignore` for build outputs and persistence directories.

## [0413c6e] — 2026-11-26
- Fixed 32/64-bit ABI and memory bugs, restricted API to sync mode for vanilla OpenEuphoria compatibility, and expanded examples.
