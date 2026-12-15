#!/usr/bin/env python3
"""Deleting a khal event removes that event and nothing else.

`CalendarService.removeItem` edits khal's sqlite db directly (khal has no
non-interactive delete). It used `LIKE '%SUMMARY:<title>%'`, so deleting "Meet"
also deleted "Meeting with Bob", and a quote in a title broke out of the SQL.
The real function runs under node; its SQL runs against a scratch db.

    python3 tools/check-calendar-delete.py
"""

import json
import re
import sqlite3
import subprocess
from pathlib import Path

SERVICE = Path(__file__).resolve().parent.parent / "dots/.config/quickshell/ii/services/CalendarService.qml"
body = re.search(r"function removeItem\(item\) \{(.*?)\n    \}", SERVICE.read_text(), re.S).group(1)

TITLES = ["Meet", "it's; done, ok", "x'; DROP TABLE events; --"]
js = f"""
const khalRemoveProcess = {{}};
const StandardPaths = {{ HomeLocation: 0, standardLocations: () => ["file:///home/u"] }};
const removeItem = new Function("item", "khalRemoveProcess", "StandardPaths", {json.dumps(body)});
process.stdout.write(JSON.stringify({json.dumps(TITLES)}.map(t => {{
    removeItem({{ content: t }}, khalRemoveProcess, StandardPaths);
    return khalRemoveProcess.command;
}})));
"""
commands = json.loads(subprocess.run(["node", "-e", js], capture_output=True, text=True, check=True).stdout)
assert all(c[0] == "sqlite3" and c[1] == "/home/u/.local/share/khal/khal.db" for c in commands), commands


def ical(summary):
    return f"BEGIN:VEVENT\r\nUID:x\r\nSUMMARY:{summary}\r\nEND:VEVENT\r\n"


# Summaries as khal stores them: iCal escapes ; and , but not quotes.
STORED = ["Meet", "Meeting with Bob", r"it's\; done\, ok", r"x'\; DROP TABLE events\; --"]
db = sqlite3.connect(":memory:")
db.execute("CREATE TABLE events(item TEXT)")
db.executemany("INSERT INTO events VALUES (?)", [(ical(s),) for s in STORED])

for command, gone in zip(commands, STORED[:1] + STORED[2:]):
    before = db.execute("SELECT count(*) FROM events").fetchone()[0]
    db.executescript(command[2])
    left = [r[0] for r in db.execute("SELECT item FROM events")]
    assert len(left) == before - 1 and ical(gone) not in left, f"deleting {gone!r} left {left}"

assert [r[0] for r in db.execute("SELECT item FROM events")] == [ical("Meeting with Bob")]
print("ok: a khal delete matches one whole SUMMARY line, quoted, never as a pattern")
