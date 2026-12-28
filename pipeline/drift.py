"""Compares a server with a new database that was built only from the files in this repository.

  drift.py <snapshot of the server>      made by ansible/drift.yml
"Flyway validate" compares files with its own history table. It does not look at the tables.
"""
import difflib
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "simulation"))
from lab import Lab  # noqa: E402



def lines(text):
    return [line.rstrip() for line in text.splitlines() if line.strip()]  # the way over SSH adds empty lines


server = lines(pathlib.Path(sys.argv[1]).read_text())
target = sys.argv[2] if len(sys.argv) > 2 else "latest"
with Lab(f"drift-{ROOT.name}") as lab:  # two labs can be checked at the same time
    lab.flyway(f"-target={target}", "migrate")
    files = lines(subprocess.run(["docker", "exec", "-i", lab.name, "bash"], input=(ROOT / "pipeline/snapshot.sh").read_text(),
                                 check=True, capture_output=True, text=True).stdout)
if len(files) < 100 or len(server) < 100:
    sys.exit(f"a snapshot is not complete: files {len(files)} lines, server {len(server)} lines")
found = [d for d in difflib.unified_diff(files, server, "files", "server", lineterm="", n=0) if d[0] in "+-" and d[:3] not in ("+++", "---")]
for d in found:
    print(("only on the server: " if d[0] == "+" else "only in the files:  ") + d[1:])
print(f"compared {len(files)} lines. RESULT: {'DRIFT, ' + str(len(found)) + ' lines differ' if found else 'NO DRIFT'}")
sys.exit(bool(found))
