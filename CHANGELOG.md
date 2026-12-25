# Changelog

All notable changes to `paho.mqtt.euphoria` are documented in this file.

## [Unreleased]

## [0.1.2] — 2026-12-25
- Removed redundant `{} = function(...)` assignments across `include/`, `demo/`, `tests/`, `docs/`, and `README.md` (calling functions directly as procedures per Euphoria 4.1+/4.2 semantics).
- Ignored Python `__pycache__/` and `*.pyc` in `.gitignore` and removed the accidentally tracked `.pyc` file.

## [0.1.1] — 2026-12-21
- Documented all 43 public routines and 111 public constants/enums in `include/ext/mqtt/*.e` and regenerated `docs/ext/mqtt/API.md` (zero undocumented symbols).
- Fixed `## Modules` anchor links in `docs/ext/mqtt/API.md` (`#loadere`, `#mqtte`, `#mqtt_threadede`, `#paho_mqtte`) to match GitHub Flavored Markdown and `build_bundle_docs.py`.
- Added clear API layers overview (Umbrella `mqtt.e`, Layer 1 Simple/Threaded, Layer 2a Complete Sync, Layer 2b Raw Async Callbacks, Utility Loader) across `mqtt.e`, `API.md`, `docs/ext/mqtt/{README,THREADING}.md`, and `README.md`.
- Removed legacy `lib/paho-mqtt3c.dll` from the repository after `v0.1.0` validation.

## [0.1.0] — 2026-12-20

### Phase 5 — 6-Architecture CI/CD & Self-Contained `paho-mqtt3cs` Releases
- Added `scripts/build_paho_mqtt.sh` cross-compiling Eclipse Paho MQTT C `1.3.14` (`paho-mqtt3cs`) with static **OpenSSL 3.5.0** (matching `EULibCurl`) and bundling Mozilla `cacert.pem` for all 6 canonical targets: `linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm`, `windows-x64`, `windows-x86`.
- Added `.github/workflows/ci.yml` (branch `master`): full TCP+TLS+Async+Threaded `eui`/`euc` test suite + new demo smoke tests on `ubuntu-latest`, and syntax checks + optional portable Mosquitto smoke test on `windows-latest` (`[RISK-022]`).
- Added `.github/workflows/release.yml` (tags `v*`): builds and verifies zero external OpenSSL/`libgcc`/`libwinpthread`/`msvcr120` deps across all 6 targets, packages `eu-mqtt-<tag>-<platform>.{tar.gz,zip}` (`lib/`, `include/ext/mqtt/`, `demo/ext/mqtt/`, `docs/ext/mqtt/`, `THIRD_PARTY_NOTICES.txt`), generates `SHA256SUMS.txt`, and publishes GitHub Releases.
- Rewrote root `README.md` in English.

### Phase 4 — Test Suite, Unified Bundle Docs & New Demos
- Added `tests/run_tests.py` (ephemeral Mosquitto TCP + self-signed TLS orchestrator supporting `eui`, `euc`, or `both`) and 4 suites:
  - `tests/t_mqtt_sync.e` (QoS 0/1/2, wildcards `+`/`#`, retained, LWT, disk persistence + reconnect)
  - `tests/t_mqtt_async.e` (500-msg burst, binary with `\0`, empty payload, `deliveryComplete`, `setCallbacksWithContext`, `connectionLost`)
  - `tests/t_mqtt_tls.e` (explicit CA + `verify=1`, auto `cacert.pem`, invalid CA rejection, `enableServerCertAuth=0`, TLS async)
  - `tests/t_mqtt_threaded.e` (Layer 1 API, multi-broker `chan_select()`, `"out_chan"` fan-in bridge, TLS shortcuts, concurrent `mqtt_close()` stress)
- Added 3 new demos + `demo/ext/mqtt/README.md`: `async_callbacks_chan.ex`, `threaded_multi_broker_select.ex`, `tls_subscriber.ex`.
- Added `docs/ext/mqtt/{README,THREADING}.md` and generated `docs/ext/mqtt/API.md` (43 routines, 111 constants) via `gen_ext_docs.py`.

### Phase 3 — Idiomatic Layer 1 API (`mqtt_threaded.e` & `mqtt.e`)
- Added `include/ext/mqtt/mqtt_threaded.e` (`namespace mqtt_threaded`) with `mqtt_open`, `mqtt_sub`, `mqtt_unsub`, `mqtt_pub`, `mqtt_wait`, `mqtt_recv`, `mqtt_is_connected`, `mqtt_msg_chan`, `mqtt_event_chan`, and `mqtt_close`.
- Implemented deadlock-free, race-free `[RISK-020]` shutdown order in `mqtt_close()`: set `shared_*` closing flag → close owned channels → `MQTTClient_disconnect()` / `MQTTClient_destroy()` → drain/destroy channels, shared flag, and C-heap context.
- Added `include/ext/mqtt/mqtt.e` (`namespace mqtt`) re-exporting Layer 1 + Layer 2 (`loader.e`, `paho_mqtt.e`, `mqtt_threaded.e`).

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
