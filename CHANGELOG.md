# Changelog

All notable changes to `paho.mqtt.euphoria` are documented in this file.

## [Unreleased]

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
