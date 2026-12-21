# AGENTS.md — `paho.mqtt.euphoria`

## Project Overview
- **Package:** `paho.mqtt.euphoria` (Bundle prefix `eu-mqtt`, module path `include/ext/mqtt/`) — official extension for the **Threaded Euphoria Bundle**
- **Current Base Commit:** `0413c6e` (branch `master`; sync-only `paho-mqtt3c.e`, `paho-mqtt3c.dll`, 10 `.ex` examples in root)
- **Objective:** Migrate to **`paho-mqtt3cs`** (Eclipse Paho MQTT C 1.3.x with static **OpenSSL 3.5.0**, matching `EULibCurl`), re-enable thread-safe `MQTTClient_setCallbacks()` (`messageArrived`, `deliveryComplete`, `connectionLost` — inspect `git show 0413c6e`), add idiomatic Layer 1 `mqtt_threaded.e` (`mqtt_open`, `mqtt_sub`, `mqtt_pub`, `mqtt_recv`, `mqtt_close`), reorganize to `SPEC_BUNDLE.md` layout, and add 6-arch CI/CD releases.
- **Targets:** `linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm`, `windows-x64`, `windows-x86`

## Shared Ecosystem Hub (READ FIRST)
Before starting any phase, read `/home/doug/eu-ecosystem/`:
- `SPEC_BUNDLE.md` — target package layout (`lib/`, `include/ext/mqtt/`, `demo/ext/mqtt/`, `docs/ext/mqtt/`), archive naming (`eu-mqtt-<tag>-<platform>.{tar.gz,zip}`), canonical `linux-arm`
- `SPEC_API_STYLE.md` — mandatory **2-layer API** ("Euphoria style": simple `mqtt_threaded.e` Layer 1 + full `paho_mqtt.e` Layer 2)
- `LOADER_TEMPLATE.e` — canonical shared-library loader + `find_ext_cacert()` (no `SetDllDirectoryW`, `object env_eudir = getenv("EUDIR")`)
- `DOCS_TEMPLATE.md` & `gen_ext_docs.py` — `--**` Markdown docstrings → `docs/ext/mqtt/{README,API,THREADING}.md` (`.e` and `.ew` are both supported by `gen_ext_docs.py`!)
- `CI_MATRIX.md` & `INSIGHTS_SHARED.md` — MinGW `-static-libgcc`, TSan/ASan, WSL2 3.8 GiB RAM limit (`-j2`), and cross-repo lessons:
  - `[EINS-002]`: Windows x86 `cdecl` callbacks require `'+'` prefix in `define_c_*` and `call_back({'+', rid})`
  - `[EINS-004]` / `[EINS-007]`: foreign C threads (Paho internal thread) auto-attach for `call_back()`, communicate **only** via `chan_send`, `thread_send`, `shared_*`, or `mutex_*`
  - `[EINS-011]`: `std/dll.e` `C_SIZE_T` is 32-bit on Win64 and `C_ULONGLONG` may be missing — use `C_POINTER` on `BITS64` and `C_UINT`/`C_LONGLONG` on `BITS32`
  - `[EINS-012]`: under `euc v4.2.0-threaded.3` + GCC 15 runners, pass `-extra-cflags -std=gnu17` and `-eudir <eu_root> -lib <eu_root>/bin/eu.a`
  - `[EINS-013]`: if writing any C shim DLL on Windows, use native Win32 TLS (`TlsAlloc`/`DllMain`) instead of `_Thread_local` to avoid `libwinpthread-1.dll`, and `pthread_once`/`InitOnceExecuteOnce` for global init
  - `[EINS-014]`: avoid `include std/math.e` in tests/demos while CI targets `euc v4.2.0-threaded.3` (`[BUG-010]`)
  - `[EINS-015]`: `cancel_*` (`cancel_create`/`cancel_is_set`/`cancel_destroy`) is absent in `v4.2.0-threaded.3` — avoid direct calls until the next `threaded_euphoria` tag (see `[RISK-013]`)
- `BUGS_AND_RISKS.md` — track `[RISK-020..022]`

## Reuse From `EULibCurl`
- Check `/home/doug/EULibCurl/scripts/build_libcurl.sh` and `.github/workflows/release.yml` for the proven 6-arch static **OpenSSL 3.5.0** cross-compile recipe and `cacert.pem` bundling.

## Rules
- Git identity: `Douglas Pereira <xfox26@gmail.com>`.
- Remote: `https://github.com/xfox26/paho.mqtt.euphoria` (branch `master`) — push to `origin` after verified phase commits.
- Execute **one phase at a time** following `/home/doug/eu-ecosystem/prompts/03_paho_mqtt.md`. Inspect existing code (`git show 0413c6e` in Phase 2) and present a concise plan before editing in each phase.
- Always pass `-batch </dev/null` when running Windows `.exe` binaries under WSL2 interop (and relative paths only).
- Cap parallel builds at `-j2` (WSL2 has ~3.8 GiB RAM + 1 GiB swap).
- **Shutdown safety (`[RISK-020]`):** in `mqtt_close()`, **first** set atomic/`shared_*` closing flag (checked at the start of callbacks) and call `MQTTClient_disconnect()`, **then** drain/close channels and destroy handles.
- **Callback memory safety:** free `MQTTClient_freeMessage()` and `MQTTClient_free()` for `topicName` inside `messageArrived` without leaks.
- **TLS:** default `trustStore` to `find_ext_cacert()` (`<eu_root>/lib/cacert.pem`) for `ssl://`/`wss://` when `enableServerCertAuth = 1` and no explicit `trustStore` is provided.
- **CI (`[RISK-022]`):** run full TCP+TLS Mosquitto broker suite on `ubuntu-latest`, and unit tests + portable Mosquitto smoke test on `windows-latest`.
- Note: `threaded_euphoria/bundle.json` update is **deferred** until all 6 extensions are released.
- Include `docs/ext/mqtt/` and `THIRD_PARTY_NOTICES.txt` in all 6 release archives per `SPEC_BUNDLE.md`.
- Update `/home/doug/eu-ecosystem/STATUS.md`, `ECOSYSTEM_STATE.json`, and `BUGS_AND_RISKS.md` after each milestone.
