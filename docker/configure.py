"""Prepare the two configuration volumes before starting Kvrocks."""
import configparser
import os
from pathlib import Path
import secrets
import subprocess

os.umask(0o077)
home = Path(os.environ["AIL_HOME"])
samples = Path("/opt/ail/configs")
kv_file = Path("/etc/ail-kv/kvrocks.conf")

# AIL selects Kvrocks namespaces by password. Match the two upstream
# templates by their sample values, but never use those values at runtime.
namespaces = {}
for line in (samples / "6383.conf").read_text().splitlines():
    if line.startswith(("requirepass ", "namespace.")):
        directive, sample = line.split()
        namespaces[sample] = directive

if not kv_file.exists():
    settings = [
        "bind 0.0.0.0",
        "port 6666",
        "maxclients 4096",
        "dir /var/lib/kvrocks",
        "pidfile /var/run/kvrocks/kvrocks.pid",
        "daemonize no",
    ]
    settings.extend(f"{key} {secrets.token_hex(32)}" for key in namespaces.values())
    temporary = kv_file.with_suffix(".tmp")
    temporary.write_text("\n".join(settings) + "\n")
    temporary.replace(kv_file)

kv = dict(line.split() for line in kv_file.read_text().splitlines())
core = home / "core.cfg"
if not core.exists():
    cfg = configparser.ConfigParser()
    cfg.optionxform = str
    cfg.read(samples / "core.cfg.sample")
    redis_hosts = {"6379": "cache", "6380": "logs", "6381": "queues"}
    for section in cfg.sections():
        options = cfg[section]
        if section.startswith("Redis"):
            options["host"] = redis_hosts[options["port"]]
            options["port"] = "6379"
        if section.startswith("Kvrocks_"):
            options["host"] = "kvrocks"
            options["port"] = kv["port"]
            options["password"] = kv[namespaces[options["password"]]]
    cfg["Notifications"]["ail_domain"] = f"https://localhost:{os.environ['AIL_PORT']}"
    with core.with_suffix(".tmp").open("w") as stream:
        cfg.write(stream)
    core.with_suffix(".tmp").replace(core)

cert = home / "server.crt"
key = home / "server.key"
if not cert.exists() or not key.exists() or subprocess.call(
    ["openssl", "x509", "-in", cert, "-checkend", "86400", "-noout"]
):
    subprocess.run([
        "openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1",
        "-noenc", "-days", "365", "-subj", "/CN=localhost",
        "-addext", "subjectAltName=DNS:localhost,IP:127.0.0.1",
        "-keyout", key, "-out", cert,
    ], check=True)

tld_cache = home / ".DomainClassifier"
tld_cache.mkdir(exist_ok=True)
(tld_cache / "tlds").write_bytes(Path("/opt/tlds").read_bytes())
