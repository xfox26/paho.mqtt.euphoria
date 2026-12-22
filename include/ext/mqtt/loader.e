--**
-- **Utility / Loader Layer** (`namespace mqtt_loader`) — Zero-config native
-- library loader for `paho.mqtt.euphoria`.
--
-- Search order (never calls `SetDllDirectoryW`):
-- 1. `<eu_root>/lib/<name>` (Bundle zero-config, relative to executable)
-- 2. `$EUDIR/lib/<name>` (explicit `EUDIR` environment variable)
-- 3. `./lib/<name>` (local repository / development checkout)
-- 4. `<name>` (OS standard library search path)
--
-- Prioritizes TLS-enabled `paho-mqtt3cs` (`libpaho-mqtt3cs.so` /
-- `paho-mqtt3cs.dll`) with an optional non-TLS fallback to `paho-mqtt3c`.

namespace mqtt_loader

include std/dll.e
include std/filesys.e
include std/machine.e
include std/os.e

-- Cached library state (initialized on main thread before workers run).
atom paho_dll_handle = 0
sequence paho_dll_name = ""
integer paho_ssl_enabled = 0

function parent_dir(sequence path)
	integer n = length(path)
	while n > 0 and path[n] != '/' and path[n] != '\\' do
		n -= 1
	end while
	if n <= 1 then
		return ""
	end if
	return path[1 .. n - 1]
end function

function exe_eu_root()
	sequence cmd = command_line()
	if length(cmd) < 1 or length(cmd[1]) = 0 then
		return ""
	end if
	sequence bin_dir = parent_dir(cmd[1])
	if length(bin_dir) = 0 then
		return ""
	end if
	return parent_dir(bin_dir)
end function

function join_lib_path(sequence base, sequence lib_name)
	if length(base) = 0 then
		return lib_name
	end if
	if base[$] = '/' or base[$] = '\\' then
		return base & "lib" & SLASH & lib_name
	end if
	return base & SLASH & "lib" & SLASH & lib_name
end function

function search_roots()
	sequence roots = {}
	sequence eu_root = exe_eu_root()
	object env_eudir = getenv("EUDIR")

	if length(eu_root) > 0 then
		roots = append(roots, eu_root)
	end if
	if atom(env_eudir) = 0 and length(env_eudir) > 0 then
		roots = append(roots, env_eudir)
	end if
	roots = append(roots, ".")
	return roots
end function

--**
-- Locate and load a shared library from `<eu_root>/lib/`, `$EUDIR/lib/`,
-- `./lib/`, or the OS standard loader search path.
-- Never calls `SetDllDirectoryW`.
--
-- Parameters:
-- - `candidates`: sequence of candidate library filenames in priority order.
-- - `display_name`: human-readable name for caller diagnostics.
--
-- Returns:
-- Shared library handle (`atom`), or `0` if not found.
public function load_ext_library(sequence candidates, sequence display_name)
	{} = display_name
	sequence roots = search_roots()

	-- 1) Explicit <root>/lib/<candidate> paths
	for r = 1 to length(roots) do
		for i = 1 to length(candidates) do
			sequence full_path = join_lib_path(roots[r], candidates[i])
			if file_exists(full_path) then
				atom lib = open_dll(full_path)
				if lib != 0 then
					return lib
				end if
			end if
		end for
	end for

	-- 2) OS standard loader fallback
	for i = 1 to length(candidates) do
		atom lib = open_dll(candidates[i])
		if lib != 0 then
			return lib
		end if
	end for

	-- Not found: return 0 so caller can raise a clear diagnostic message
	return 0
end function

--**
-- Locate a bundled `cacert.pem` CA certificate bundle under `<eu_root>/lib/`,
-- `$EUDIR/lib/`, or `./lib/`.
--
-- Returns:
-- Path string to `cacert.pem`, or `""` if not found.
public function find_ext_cacert()
	sequence roots = search_roots()

	for r = 1 to length(roots) do
		sequence ca_path = join_lib_path(roots[r], "cacert.pem")
		if file_exists(ca_path) then
			return ca_path
		end if
	end for

	return ""
end function

--**
-- Apply the `'+'` `cdecl` calling-convention prefix automatically on
-- Windows 32-bit builds (`[EINS-002]` / `[RISK-021]`).
public function c_sym(sequence name)
	ifdef WINDOWS then
		ifdef BITS32 then
			return "+" & name
		end ifdef
	end ifdef
	return name
end function

--**
-- Read a pointer-width unsigned integer from raw memory address `ptr`.
public function peek_address(atom ptr)
	ifdef BITS64 then
		return peek8u(ptr)
	elsedef
		return peek4u(ptr)
	end ifdef
end function

--**
-- Write a pointer-width unsigned integer to raw memory address `ptr`.
public procedure poke_address(atom ptr, atom val)
	ifdef BITS64 then
		poke8(ptr, val)
	elsedef
		poke4(ptr, val)
	end ifdef
end procedure

function try_load_named(sequence candidates)
	sequence roots = search_roots()

	for r = 1 to length(roots) do
		for i = 1 to length(candidates) do
			sequence full_path = join_lib_path(roots[r], candidates[i])
			if file_exists(full_path) then
				atom lib = open_dll(full_path)
				if lib != 0 then
					return {lib, full_path}
				end if
			end if
		end for
	end for

	for i = 1 to length(candidates) do
		atom lib = open_dll(candidates[i])
		if lib != 0 then
			return {lib, candidates[i]}
		end if
	end for

	return {0, ""}
end function

--**
-- Load the Eclipse Paho MQTT C shared library, prioritizing TLS-enabled
-- `paho-mqtt3cs` with an optional non-TLS fallback to `paho-mqtt3c`.
--
-- Returns:
-- Shared library handle (`atom`), or `0` if neither library could be loaded.
public function load_paho_mqtt_library()
	if paho_dll_handle != 0 then
		return paho_dll_handle
	end if

	sequence ssl_candidates
	sequence plain_candidates
	ifdef WINDOWS then
		ssl_candidates = {"paho-mqtt3cs.dll"}
		plain_candidates = {"paho-mqtt3c.dll"}
	elsedef
		ssl_candidates = {"libpaho-mqtt3cs.so", "libpaho-mqtt3cs.so.1"}
		plain_candidates = {"libpaho-mqtt3c.so", "libpaho-mqtt3c.so.1"}
	end ifdef

	sequence res = try_load_named(ssl_candidates)
	if res[1] != 0 then
		paho_dll_handle = res[1]
		paho_dll_name = res[2]
		paho_ssl_enabled = 1
		return paho_dll_handle
	end if

	res = try_load_named(plain_candidates)
	if res[1] != 0 then
		paho_dll_handle = res[1]
		paho_dll_name = res[2]
		paho_ssl_enabled = 0
		return paho_dll_handle
	end if

	return 0
end function

--**
-- Return the cached Paho MQTT C shared library handle, aborting with a clear
-- diagnostic message if neither `paho-mqtt3cs` nor `paho-mqtt3c` is available.
public function get_paho_mqtt_dll()
	atom lib = load_paho_mqtt_library()
	if lib <= 0 then
		puts(2, "ERROR [eu-mqtt]: could not load paho-mqtt3cs or paho-mqtt3c shared library " &
			"(expected lib/libpaho-mqtt3cs.so or lib/paho-mqtt3cs.dll).\n")
		abort(1)
	end if
	return lib
end function

--**
-- Return the filename or resolved path of the loaded Paho MQTT C library.
public function paho_loaded_library()
	return paho_dll_name
end function

--**
-- Return `1` if the TLS-enabled `paho-mqtt3cs` library is loaded, `0` otherwise.
public function paho_has_ssl()
	return paho_ssl_enabled
end function
