"""Initialize a new deployment without resetting existing users."""
import os
from pathlib import Path
import subprocess
import sys

sys.path.append(os.environ["AIL_BIN"])
from lib import ail_users
from lib.ConfigLoader import ConfigLoader

os.umask(0o077)
config = ConfigLoader()
for name in config.get_config_sections():
    if name.startswith("Kvrocks_"):
        config.get_db_conn(name).ping()
    if name.startswith("Redis"):
        config.get_redis_conn(name).ping()

if not ail_users.get_nb_users():
    # Upstream also prints the password and API key to stdout.
    script = Path(os.environ["AIL_FLASK"]) / "create_default_user.py"
    subprocess.run([sys.executable, script], check=True, stdout=subprocess.DEVNULL)

os.execvp(sys.argv[1], sys.argv[1:])
