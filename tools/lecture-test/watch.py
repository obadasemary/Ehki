import json, os, subprocess, sys, time
from common import memory

output, name, *command = sys.argv[1:]


def family(root):
    table = [line.split(None, 2) for line in subprocess.run(["ps", "-axo", "pid=,ppid=,comm="], capture_output=True, text=True).stdout.splitlines()]
    found, grown = {root}, True
    while grown:
        more = {int(pid) for pid, parent, _ in table if int(parent) in found} - found
        found |= more
        grown = bool(more)
    return [int(pid) for pid, _, program in table if int(pid) in found and os.path.basename(program.strip()) == name]


def heat():
    text = subprocess.run(["pmset", "-g", "therm"], capture_output=True, text=True).stdout
    return [line for line in text.splitlines() if "=" in line]


start = time.monotonic()
process = subprocess.Popen(command)
with open(output, "w") as file:
    while process.poll() is None:
        for pid in family(process.pid):
            if found := memory(pid):
                file.write(json.dumps({"at": round(time.monotonic() - start, 1), "pid": pid, "load": os.getloadavg()[0], "heat": heat(), **found}) + "\n")
                file.flush()
        time.sleep(1)
    file.write(json.dumps({"at": round(time.monotonic() - start, 1), "ended": process.returncode}) + "\n")
sys.exit(process.returncode)
