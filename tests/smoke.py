"""Run inside the web service of a fresh test deployment."""
import base64
import gzip
import json
import os
from pathlib import Path
import ssl
import sys
import time
from urllib.request import Request, urlopen
import uuid

home = Path(os.environ["AIL_HOME"])
credentials = home / "DEFAULT_PASSWORD"
assert credentials.stat().st_mode & 0o077 == 0
values = dict(line.split("=", 1) for line in credentials.read_text().splitlines() if "=" in line)
context = ssl.create_default_context(cafile=str(home / "server.crt"))


def api(endpoint, payload=None):
    data = json.dumps(payload).encode() if payload else None
    headers = {"X-AIL-AUTH": values["API_Key"], "Content-Type": "application/json"}
    request = Request(f"https://localhost:7000/api/v1/{endpoint}", data, headers)
    with urlopen(request, context=context, timeout=10) as response:
        return json.load(response)


assert api("ping")["status"] == "pong"
instance = api("uuid")["uuid"]
state = home / "smoke-test.json"
if sys.argv[1] == "submit":
    item = uuid.uuid4().hex
    content = f"AIL Compose smoke test {item}".encode()
    payload = {
        "source": "compose",
        "meta": {"id": item},
        "data": base64.b64encode(gzip.compress(content)).decode(),
    }
    assert api("import/json/item", payload)["status"] == "success"
    state.write_text(json.dumps([instance, item]))
else:
    previous_instance, item = json.loads(state.read_text())
    assert instance == previous_instance

for _ in range(60):
    path = next((home / "PASTES" / "compose").rglob(f"{item}.gz"), None)
    if path:
        assert gzip.decompress(path.read_bytes()) == f"AIL Compose smoke test {item}".encode()
        break
    time.sleep(1)
else:
    raise RuntimeError("The submitted item did not reach the shared storage")
print("API and stored item verified")
