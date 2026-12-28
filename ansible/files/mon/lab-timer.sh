#!/bin/bash
# lab-timer <name> <seconds> <command>: runs a command now and then again and again. Prints "changed" if new.
set -euo pipefail
s=/etc/systemd/system/$1.service; t=/etc/systemd/system/$1.timer
new=$(printf '[Unit]\nDescription=%s\n[Service]\nType=oneshot\nExecStart=%s\n' "$1" "$3")
when=$(printf '[Unit]\nDescription=%s\n[Timer]\nOnActiveSec=1\nOnBootSec=30\nOnUnitActiveSec=%s\nAccuracySec=1\n[Install]\nWantedBy=timers.target\n' "$1" "$2")
if [ "$(cat "$s" 2>/dev/null)" != "$new" ] || [ "$(cat "$t" 2>/dev/null)" != "$when" ]; then
  echo "$new" > "$s"; echo "$when" > "$t"
  systemctl daemon-reload; systemctl enable "$1.timer" 2>/dev/null; systemctl restart "$1.timer"; echo changed
fi
