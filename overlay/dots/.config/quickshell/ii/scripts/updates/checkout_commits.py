#!/usr/bin/env python3
"""What the remote of an ii-ren checkout has that the installed shell does not.

Usage: checkout_commits.py DIR            DIR holds the .active-ren that ./ren install left
       checkout_commits.py DIR --recent=N the newest N commits instead

Prints the JSON of fetch_commits.py plus "head", the commit an update would bring (the
installed one when there is nothing new), and "base", where the two histories part. It asks
git, not GitHub, so a private remote works. It changes no branch: new objects are fetched,
no ref moves. Commits that leave patches/, overlay/ and upstream alone do not count.
"""

import json
import os
import subprocess
import sys
from pathlib import Path

CONTENT = ("patches", "overlay", "upstream")
LOOK_BACK = 300
BODY_CHARS = 400
# Nobody is there to answer a question about a password or a host key.
ENV = {**os.environ, "GIT_TERMINAL_PROMPT": "0", "GIT_OPTIONAL_LOCKS": "0",
       "GIT_SSH_COMMAND": os.environ.get("GIT_SSH_COMMAND", "ssh") + " -oBatchMode=yes -oConnectTimeout=10"}


class Unknown(Exception):
    pass


def git(root, *args, stdin=None):
    r = subprocess.run(["git", "-C", root, *args], capture_output=True, text=True, errors="replace",
                       input=stdin, env=ENV, timeout=40)
    if r.returncode:
        raise Unknown(r.stderr.strip() or f"git {args[0]} failed")
    return r.stdout


def has(root, sha):
    try:
        git(root, "cat-file", "-e", f"{sha}^{{commit}}")
        return True
    except Unknown:
        return False


def remote_head(root, branch):
    answer = git(root, "ls-remote", "origin", f"refs/heads/{branch}").split()
    if not answer:
        raise Unknown(f"origin has no branch {branch}")
    if not has(root, answer[0]):
        git(root, "fetch", "-q", "--no-tags", "--no-write-fetch-head", "--no-recurse-submodules",
            "--refmap=", "origin", f"refs/heads/{branch}")
    return answer[0]


def commits(root, *what):
    fields = git(root, "log", "--no-color", "--format=%H%x1f%s%x1f%b%x1f%an%x1f%aI%x1e", *what)
    out = []
    for entry in fields.split("\x1e"):
        if entry.strip():
            sha, subject, body, author, date = entry.strip("\n").split("\x1f")
            body = body.strip()
            if len(body) > BODY_CHARS:
                body = body[:BODY_CHARS].rstrip() + "…"
            out.append({"sha": sha, "subject": subject.strip(), "body": body, "author": author, "date": date})
    return out


def holder(root, head, content):
    """The newest commit of head's history with exactly this content, or None."""
    if len(content) != len(CONTENT) or not all(content):
        return None
    shas = git(root, "rev-list", f"--max-count={LOOK_BACK}", head).split()
    asked = "".join(f"{sha}:{name}\n" for sha in shas for name in CONTENT)
    # A submodule is a commit this repository lacks, yet --batch-check still names it.
    ids = [line.split()[0] for line in git(root, "cat-file", "--batch-check=%(objectname)", stdin=asked).splitlines()]
    n = len(CONTENT)
    return next((sha for i, sha in enumerate(shas) if ids[i * n:i * n + n] == content), None)


def news(marker):
    root, installed = marker["root"], marker["commit"]
    head = remote_head(root, marker.get("branch") or "main")
    base = holder(root, head, marker.get("content") or [])
    if not base and has(root, installed):
        base = git(root, "merge-base", installed, head).strip()
    if not base:
        return {"head": head, "base": "", "ahead": 0, "truncated": False, "commits": []}
    new = commits(root, f"{base}..{head}", "--", *CONTENT)
    return {"head": head if new else installed, "base": base, "ahead": len(new), "truncated": False, "commits": new}


def main(argv):
    places = [a for a in argv if not a.startswith("--")]
    recent = next((int(a.partition("=")[2]) for a in argv if a.startswith("--recent=")), 0)
    if len(places) != 1:
        sys.stderr.write(__doc__)
        return 2
    try:
        marker = json.loads(Path(places[0], ".active-ren").read_text())
        if recent:
            out = {"ahead": 0, "truncated": False,
                   "commits": commits(marker["root"], f"--max-count={recent}", marker["commit"])}
        else:
            out = news(marker)
    except (Unknown, OSError, ValueError, KeyError, subprocess.TimeoutExpired) as exc:
        sys.stderr.write(f"checkout_commits: {exc}\n")
        return 1
    json.dump(out, sys.stdout, separators=(",", ":"), ensure_ascii=False)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
