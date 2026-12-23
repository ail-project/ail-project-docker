"""Build Supervisor's program list from the pinned AIL launcher's workers."""
import os
from pathlib import Path
import re
import subprocess
import sys

sys.path.append(os.environ["AIL_BIN"])
from lib.ConfigLoader import ConfigLoader

config = ConfigLoader()
supervisor = "/tmp/supervisord.conf"

if "--check" in sys.argv:
    # Supervisor can report RUNNING before large Python imports have finished.
    subprocess.run(["supervisorctl", "-c", supervisor, "status"], check=True)
    queues = config.get_redis_conn("Redis_Queues")
    required = {"FeederModuleImporter", "Mixer", "Global", "SubmitPaste", "Hosts", "DomClassifier"}
    sys.exit(0 if required <= queues.smembers("modules") else 1)


root = Path("/opt/ail/bin")
launcher = (root / "LAUNCH.sh").read_text()
# Preserve upstream working directories and duplicate workers (Retro_Hunt).
# Ignore commented commands, optional Pystemon and the one-shot updater.
pattern = r'^\s*screen -S "Script_AIL".*?cd \$\{AIL_BIN\}/(\w+); \$\{ENV_PY\} \./(\w+\.py);'
scripts = re.findall(pattern, launcher, re.MULTILINE)
if len(scripts) != 50 or not {"Mixer.py", "Global.py", "SubmitPaste.py"} <= {name for _, name in scripts}:
    raise RuntimeError("Review worker extraction against bin/LAUNCH.sh")

programs = [Path("/opt/docker/supervisord.conf").read_text()]
for index, (directory, script) in enumerate(scripts):
    if script == "Translation.py" and not config.get_config_str("Translation", "libretranslate"):
        continue
    path = root / directory / script
    if not path.is_file():
        raise FileNotFoundError(path)
    programs.append(f"""
[program:{path.stem}-{index}]
directory={path.parent}
command=python {script}
autorestart=true
startsecs=15
stopasgroup=true
redirect_stderr=true
stdout_logfile=/dev/stdout
stdout_logfile_maxbytes=0
""")

# Only clear queue statistics when (re)starting the worker processes.
subprocess.run([sys.executable, "AIL_Init.py"], cwd=root, check=True)
Path(supervisor).write_text("".join(programs))
os.execlp("supervisord", "supervisord", "-c", supervisor)
