#!/usr/bin/env python3
"""Run every check that needs no display and no running quickshell, then the design law.

Runs tools/check-*.py, the shell's *.test.js (first line `// node <path>`, run from the
shell dir) and the test_*.py beside its code, then `check-design.py --diff REF`. A check
that starts `qs` or a QML runner is skipped: it is found by reading its subprocess calls,
so a new one is skipped without a list to keep. CI runs this (.github/workflows/checks.yml).

  python3 tools/run-checks.py [REF] [-k TEXT] [--list]
"""
import argparse
import ast
import fnmatch
import os
import re
import shlex
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOLS = ROOT / "tools"
SHELL = ROOT / "dots/.config/quickshell/ii"
TIMEOUT = 600

# Programs that open a window or a Quickshell instance.
LAUNCHERS = {"qs", "quickshell", "qml", "qml6", "qmlscene", "qmltestrunner"}
SPAWNERS = {"run", "Popen", "call", "check_call", "check_output"}
# Prefixes that run the next word as the program.
WRAPPERS = {"timeout", "env", "stdbuf", "dbus-run-session"}


def strings_in(node):
    return [n.value for n in ast.walk(node) if isinstance(n, ast.Constant) and isinstance(n.value, str)]


def program_names(argv, assigned):
    """What an argv list literal may run: its first word past any wrapper and its options."""
    words = list(argv.elts)
    while words:
        head = words.pop(0)
        values = assigned.get(head.id, []) if isinstance(head, ast.Name) else strings_in(head)
        names = {os.path.basename(v) for v in values}
        if not names & WRAPPERS:
            return names
        while words and isinstance(words[0], ast.Constant) and re.fullmatch(r"-.*|\d+[smh]?|\w+=.*", str(words[0].value)):
            words.pop(0)
    return set()


def launcher(path):
    """The QML runner a check starts, or None."""
    try:
        tree = ast.parse(path.read_text(), str(path))
    except SyntaxError:
        return None  # runs, and fails with the error
    assigned = {}
    for node in ast.walk(tree):
        if isinstance(node, ast.Assign):
            for target in node.targets:
                if isinstance(target, ast.Name):
                    assigned.setdefault(target.id, []).extend(strings_in(node.value))
    for node in ast.walk(tree):
        if not (isinstance(node, ast.Call) and node.args):
            continue
        func = node.func
        name = func.attr if isinstance(func, ast.Attribute) else getattr(func, "id", None)
        if name in SPAWNERS and isinstance(node.args[0], (ast.List, ast.Tuple)):
            hit = program_names(node.args[0], assigned) & LAUNCHERS
            if hit:
                return sorted(hit)[0]
    return None


def js_command(path):
    """The node command a .test.js names on its first line."""
    first = path.read_text().split("\n", 1)[0]
    match = re.fullmatch(r"//\s*(node\s+\S.*)", first.strip())
    if not match:
        return None
    argv = shlex.split(match.group(1))
    return argv if len(argv) > 1 and (SHELL / argv[1]).resolve() == path.resolve() else None


def shell_files(pattern):
    """Files under the shell dir matching `pattern`, new ones included, ignored ones not."""
    listed = subprocess.run(["git", "-C", str(SHELL), "ls-files", "--cached", "--others", "--exclude-standard",
                             "--full-name"], capture_output=True, text=True)
    if listed.returncode:
        return sorted(SHELL.rglob(pattern))
    paths = (ROOT / line for line in listed.stdout.splitlines())
    return sorted({p for p in paths if fnmatch.fnmatch(p.name, pattern) and p.is_file()})


def collect():
    """[(label, argv or None, cwd, why skipped or broken)]"""
    jobs = []
    for path in sorted(TOOLS.glob("check-*.py")):
        if path.name == "check-design.py":
            continue
        qml = launcher(path)
        jobs.append((path.name, [sys.executable, str(path)], ROOT, qml and f"starts {qml}"))
    for path in shell_files("*.test.js"):
        rel = path.relative_to(SHELL)
        argv = js_command(path)
        jobs.append((str(rel), argv, SHELL, None if argv else "BROKEN: first line is not `// node " + str(rel) + "`"))
    for path in shell_files("test_*.py"):
        jobs.append((str(path.relative_to(SHELL)), [sys.executable, str(path.relative_to(SHELL))], SHELL, None))
    return jobs


def cause(output):
    """A one-line reason for a failure, naming a missing module or program."""
    if m := re.search(r"ModuleNotFoundError: No module named '([\w.]+)'", output):
        return f"missing Python module `{m.group(1).split('.')[0]}`"
    if m := re.search(r"FileNotFoundError: \[Errno 2\] No such file or directory: '([^'/]+)'", output):
        return f"missing program `{m.group(1)}`"
    if m := re.search(r"Error: Cannot find module '([^']+)'", output):
        return f"missing node module `{m.group(1)}`"
    lines = [line for line in output.strip().splitlines() if line.strip()]
    return lines[-1][:200] if lines else "no output"


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    ap.add_argument("ref", nargs="?", default="HEAD", help="design-law diff base (default HEAD)")
    ap.add_argument("-k", metavar="TEXT", help="only checks whose name contains TEXT")
    ap.add_argument("--list", action="store_true", help="print what would run or be skipped")
    args = ap.parse_args()

    jobs = [j for j in collect() if not args.k or args.k in j[0]]
    jobs.append((f"check-design.py --diff {args.ref}",
                 [sys.executable, str(TOOLS / "check-design.py"), "--diff", args.ref], ROOT, None))
    if args.list:
        for label, _, _, skip in jobs:
            print(f"{'skip' if skip else 'run '}  {label}" + (f"  ({skip})" if skip else ""))
        return 0

    passed, failed, skipped = [], [], []
    start = time.monotonic()
    for label, argv, cwd, skip in jobs:
        if skip and not skip.startswith("BROKEN"):
            skipped.append((label, skip))
            continue
        if skip:
            failed.append((label, skip[len("BROKEN: "):], ""))
            print(f"FAIL  {label}: {failed[-1][1]}", flush=True)
            continue
        began = time.monotonic()
        try:
            result = subprocess.run(argv, cwd=cwd, stdin=subprocess.DEVNULL, capture_output=True,
                                    text=True, errors="replace", timeout=TIMEOUT)
            output, code = result.stdout + result.stderr, result.returncode
        except subprocess.TimeoutExpired as e:
            output, code = f"{e.stdout or ''}{e.stderr or ''}\ntimed out after {TIMEOUT}s", -1
        took = time.monotonic() - began
        if code == 0:
            passed.append(label)
            print(f"ok    {label} ({took:.1f}s)", flush=True)
        else:
            failed.append((label, cause(output), output))
            print(f"FAIL  {label} ({took:.1f}s): {failed[-1][1]}", flush=True)

    for label, why, output in failed:
        print(f"\n===== {label}: {why}\n" + "\n".join(output.strip().splitlines()[-40:]))
    print(f"\n{len(passed)} passed, {len(failed)} failed, {len(skipped)} skipped "
          f"in {time.monotonic() - start:.0f}s")
    if skipped:
        print("skipped (need a display or a running quickshell):")
        for label, why in skipped:
            print(f"  {label}: {why}")
    if failed:
        print("failed:")
        for label, why, _ in failed:
            print(f"  {label}: {why}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
