"""mailcraft-accent FILE: set MailCraft's accent to the #rrggbb in FILE.

A running MailCraft is told over its control port. A closed one gets the
colour written to ui.json, which it only reads at start.
"""
import json
import os
import re
import socket
import sys
import time
from pathlib import Path

PORT = int(os.environ.get("MAILCRAFT_CONTROL_PORT", "7991"))
DIR = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "mailcraft"


def live(color):
    """True if a running window took the colour."""
    # A window that is still starting refuses commands, so ask again.
    for _ in range(30):
        try:
            key = (DIR / f"control-key.local-{PORT}").read_text().strip()
            with socket.create_connection(("127.0.0.1", PORT), timeout=5) as s:
                request = {"id": 1, "key": key, "method": "ui.accent", "params": {"accent": color}}
                s.sendall((json.dumps(request) + "\n").encode())
                reply = json.loads(s.makefile().readline())
        except (OSError, ValueError):
            return False
        if reply.get("ok") is True or "still opening" not in str(reply.get("error")):
            return reply.get("ok") is True
        time.sleep(1)
    return False


def saved(color):
    path = DIR / "ui.json"
    if not path.exists():
        return
    prefs = json.loads(path.read_text())
    prefs.update(accent="custom", customAccent=color)
    tmp = path.with_suffix(".json.accent-tmp")
    tmp.touch(mode=0o600)
    tmp.write_text(json.dumps(prefs, indent=2))
    tmp.replace(path)


color = Path(sys.argv[1]).read_text().strip()
if not re.fullmatch(r"#[0-9a-fA-F]{6}", color):
    sys.exit(f"mailcraft-accent: not a colour: {color!r}")
if not live(color):
    saved(color)
