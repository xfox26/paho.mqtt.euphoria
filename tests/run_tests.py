#!/usr/bin/env python3
"""Run paho.mqtt.euphoria test suites against an ephemeral Mosquitto broker."""

import argparse
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time


def find_free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def wait_for_port(port: int, timeout: float = 5.0) -> None:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=0.2):
                return
        except OSError:
            time.sleep(0.05)
    raise RuntimeError(f"Mosquitto did not open port {port} within {timeout}s")


def gen_test_certs(tmp_dir: str) -> tuple[str, str, str]:
    ca_key = os.path.join(tmp_dir, "ca.key")
    ca_crt = os.path.join(tmp_dir, "ca.crt")
    srv_key = os.path.join(tmp_dir, "server.key")
    srv_csr = os.path.join(tmp_dir, "server.csr")
    srv_crt = os.path.join(tmp_dir, "server.crt")
    ext_cnf = os.path.join(tmp_dir, "ext.cnf")

    subprocess.run(
        [
            "openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
            "-days", "1", "-subj", "/CN=EuMqttTestCA",
            "-keyout", ca_key, "-out", ca_crt,
        ],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    with open(ext_cnf, "w", encoding="utf-8") as f:
        f.write(
            "subjectAltName=DNS:localhost,IP:127.0.0.1\n"
            "basicConstraints=CA:FALSE\n"
            "keyUsage=digitalSignature,keyEncipherment\n"
            "extendedKeyUsage=serverAuth\n"
        )
    subprocess.run(
        [
            "openssl", "req", "-newkey", "rsa:2048", "-nodes",
            "-subj", "/CN=localhost",
            "-keyout", srv_key, "-out", srv_csr,
        ],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    subprocess.run(
        [
            "openssl", "x509", "-req", "-in", srv_csr,
            "-CA", ca_crt, "-CAkey", ca_key, "-CAcreateserial",
            "-out", srv_crt, "-days", "1", "-extfile", ext_cnf,
        ],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    return ca_crt, srv_crt, srv_key


def run_one(mode: str, test_file: str, args, env: dict, tmp_dir: str) -> None:
    repo_root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    inc_local = os.path.join(repo_root, "include")
    eu_inc = os.path.join(args.eudir, "include") if args.eudir else ""

    print(f"\n=== [{mode}] {test_file} ===")
    if mode == "eui":
        cmd = [args.eui, "-batch", "-i", inc_local]
        if eu_inc:
            cmd.extend(["-i", eu_inc])
        cmd.append(test_file)
        subprocess.run(cmd, cwd=repo_root, env=env, check=True)
    else:
        exe_name = os.path.splitext(os.path.basename(test_file))[0]
        if os.name == "nt":
            exe_name += ".exe"
        exe_path = os.path.join(tmp_dir, exe_name)
        cmd = [args.euc, "-batch", "-o", exe_path, "-i", inc_local]
        if args.eudir:
            cmd.extend(["-eudir", args.eudir])
        if args.lib:
            cmd.extend(["-lib", args.lib])
        for cf in args.extra_cflags:
            cmd.extend(["-extra-cflags", cf])
        cmd.append(test_file)
        subprocess.run(cmd, cwd=repo_root, env=env, check=True)
        subprocess.run([exe_path], cwd=repo_root, env=env, check=True)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=["eui", "euc", "both"], default="eui")
    parser.add_argument("--eui", default="eui")
    parser.add_argument("--euc", default="euc")
    parser.add_argument("--eudir", default="")
    parser.add_argument("--lib", default="")
    parser.add_argument("--extra-cflags", action="append", default=[])
    parser.add_argument("--mosquitto", default=shutil.which("mosquitto") or "mosquitto")
    parser.add_argument("--no-tls", action="store_true")
    parser.add_argument("--suites", nargs="*", default=[])
    args = parser.parse_args()

    repo_root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    lib_dir = os.path.join(repo_root, "lib")
    os.makedirs(lib_dir, exist_ok=True)
    temp_ca_path = os.path.join(lib_dir, "cacert.pem")
    created_temp_ca = False

    modes = ["eui", "euc"] if args.mode == "both" else [args.mode]
    default_suites = [
        "tests/t_mqtt_sync.e",
        "tests/t_mqtt_async.e",
        "tests/t_mqtt_threaded.e",
    ]
    if not args.no_tls:
        default_suites.insert(2, "tests/t_mqtt_tls.e")
    suites = args.suites or default_suites

    with tempfile.TemporaryDirectory(prefix="eu_mqtt_test_") as tmp_dir:
        os.chmod(tmp_dir, 0o755)
        tcp_port = find_free_port()
        tls_port = 0
        ca_crt = ""
        conf_lines = [
            f"listener {tcp_port} 127.0.0.1",
            "allow_anonymous true",
            "persistence false",
            "log_dest stderr",
        ]

        if not args.no_tls:
            tls_port = find_free_port()
            ca_crt, srv_crt, srv_key = gen_test_certs(tmp_dir)
            for cert_path in (ca_crt, srv_crt, srv_key):
                os.chmod(cert_path, 0o644)
            conf_lines.extend([
                f"listener {tls_port} 127.0.0.1",
                "allow_anonymous true",
                f"cafile {ca_crt}",
                f"certfile {srv_crt}",
                f"keyfile {srv_key}",
                "tls_version tlsv1.2",
            ])
            if not os.path.exists(temp_ca_path):
                shutil.copy2(ca_crt, temp_ca_path)
                created_temp_ca = True

        conf_path = os.path.join(tmp_dir, "mosq.conf")
        with open(conf_path, "w", encoding="utf-8") as f:
            f.write("\n".join(conf_lines) + "\n")
        os.chmod(conf_path, 0o644)

        persist_dir = os.path.join(tmp_dir, "persist")
        os.makedirs(persist_dir, exist_ok=True)
        mosq_log = os.path.join(tmp_dir, "mosquitto.log")

        with open(mosq_log, "w", encoding="utf-8") as log_f:
            proc = subprocess.Popen(
                [args.mosquitto, "-c", conf_path],
                stdout=log_f,
                stderr=subprocess.STDOUT,
            )
            try:
                try:
                    wait_for_port(tcp_port)
                    if tls_port:
                        wait_for_port(tls_port)
                except Exception:
                    log_f.flush()
                    with open(mosq_log, "r", encoding="utf-8", errors="replace") as rf:
                        print("=== Mosquitto log ===\n" + rf.read(), file=sys.stderr)
                    raise

                env = os.environ.copy()
                env["MQTT_TEST_PORT"] = str(tcp_port)
                env["MQTT_TEST_PERSIST_DIR"] = persist_dir
                if tls_port:
                    env["MQTT_TEST_TLS_PORT"] = str(tls_port)
                    env["MQTT_TEST_CA"] = ca_crt
                    env["MQTT_TEST_AUTO_CA"] = "1" if created_temp_ca else "0"

                for mode in modes:
                    for suite in suites:
                        run_one(mode, suite, args, env, tmp_dir)
            finally:
                proc.terminate()
                try:
                    proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    proc.kill()
                if created_temp_ca and os.path.exists(temp_ca_path):
                    os.remove(temp_ca_path)

    print("\nAll requested MQTT test suites passed!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
