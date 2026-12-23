#!/usr/bin/env python3
"""What the running shell costs, read from /proc: no root, no perf, nothing is sent to it.

Prints CPU time and wakeups per second, every program it starts, and each stretch in which
its interface thread worked without a rest (past 16 ms a frame comes late).
Everything closed and nobody typing: 2-4 ms CPU/s, 12-26 wakeups/s, hardly a program.
For a surface, open and close it twice meanwhile; what is normal is in
.github/PERFORMANCE-LAB.md.

Usage: python3 tools/probe-load.py [seconds, 30] [pid]
"""
import collections
import os
import subprocess
import sys
import time

STEP = 0.002  # s between looks: fine enough for a frame, about 2 % of one core
LONG = 0.012  # s


def shell_pid():
    """The desktop's shell, `qs -c ii`, before any test copy beside it."""
    found = subprocess.run(["pgrep", "-u", str(os.getuid()), "-x", "qs|quickshell"], capture_output=True, text=True)
    pids = found.stdout.split()
    if not pids:
        sys.exit("no shell is running")
    return int(next((p for p in pids if " -c ii " in command(p) + " "), pids[0]))


def command(pid):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            return f.read().replace(b"\0", b" ").decode(errors="replace").strip()
    except OSError:
        return ""


def slices(pid):
    """How often any of its threads got the CPU, which at rest is how often it woke."""
    total = 0
    for thread in os.listdir(f"/proc/{pid}/task"):
        try:
            with open(f"/proc/{pid}/task/{thread}/schedstat") as f:
                total += int(f.read().split()[2])
        except OSError:
            pass  # the thread ended
    return total


def reaped(pid):
    """CPU ms of the programs it started that have ended."""
    with open(f"/proc/{pid}/stat") as f:
        fields = f.read().rsplit(")", 1)[1].split()
    return (int(fields[13]) + int(fields[14])) * 1000 / os.sysconf("SC_CLK_TCK")


def memory(pid):
    with open(f"/proc/{pid}/smaps_rollup") as f:
        return next(int(line.split()[1]) / 1024 for line in f if line.startswith("Pss:"))


def main():
    seconds = float(sys.argv[1]) if len(sys.argv) > 1 else 30
    pid = int(sys.argv[2]) if len(sys.argv) > 2 else shell_pid()
    own, clock = command(pid), (~pid << 3) | 2  # the process's CPU clock, clock_getcpuclockid(3)
    thread = open(f"/proc/{pid}/task/{pid}/stat")
    children = open(f"/proc/{pid}/task/{pid}/children")

    def interface():
        with open(f"/proc/{pid}/task/{pid}/schedstat") as f:
            return int(f.read().split()[0]) / 1e9

    cpu, ran, woke, kids = time.clock_gettime(clock), interface(), slices(pid), reaped(pid)
    start = now = time.monotonic()
    busy_since, stretches, programs = None, [], {}
    old = set(children.read().split())
    while now - start < seconds:
        time.sleep(STEP)
        now = time.monotonic()
        thread.seek(0)
        # R is running or waiting for a CPU: beside a game the thread is late all the same.
        if thread.read().rsplit(")", 1)[1].split()[0] == "R":
            busy_since = busy_since or now
        elif busy_since:
            if now - busy_since >= LONG:
                stretches.append((now - busy_since, busy_since - start))
            busy_since = None
        children.seek(0)
        for kid in set(children.read().split()) - old:
            # Until it has become the program, a child still carries the shell's own name.
            if programs.get(kid, own) == own:
                programs[kid] = command(kid) or programs.get(kid, own)
    took = now - start

    print(f"{took:.0f} s of pid {pid}, {memory(pid):.0f} MB (PSS)")
    print(f"CPU       {(time.clock_gettime(clock) - cpu) * 1000 / took:.1f} ms/s, "
          f"interface thread {(interface() - ran) * 1000 / took:.1f}")
    print(f"wakeups   {(slices(pid) - woke) / took:.0f} /s")
    print(f"programs  {len(programs)} started, {reaped(pid) - kids:.0f} ms CPU")
    names = collections.Counter("(ended at once)" if name == own else name[:90] for name in programs.values())
    for name, count in names.most_common(12):
        print(f"  {count:3d} x {name}")
    print(f"stretches {len(stretches)} of {LONG * 1000:.0f} ms or more")
    for length, at in sorted(stretches, reverse=True)[:8]:
        print(f"  {length * 1000:4.0f} ms at {at:.1f} s")


if __name__ == "__main__":
    main()
