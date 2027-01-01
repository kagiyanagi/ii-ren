#!/usr/bin/env python3
"""Gate for what Settings says about updates: checkout_commits.py against toy repositories.

No network. It asserts that an update is announced for commits that change the shell and not
for docs, that a shell installed before its commit was made or its history rewritten still
knows it is current, that unpushed work is not an update, and that asking moves no ref.
"""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "build/dots/.config/quickshell/ii/scripts/updates/checkout_commits.py"


def main():
    with tempfile.TemporaryDirectory(prefix="check-ren-updates-") as tmp:
        tmp = Path(tmp)
        (tmp / "gitconfig").write_text("[init]\n\tdefaultBranch = main\n")
        os.environ.update(GIT_CONFIG_GLOBAL=str(tmp / "gitconfig"), GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="t",
                          GIT_AUTHOR_EMAIL="t@t.invalid", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t.invalid")
        far, mine, other = tmp / "far.git", tmp / "mine", tmp / "other"

        def git(cwd, *a):
            return subprocess.run(["git", *a], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()

        def commit(repo, path, text, subject):
            (repo / path).parent.mkdir(exist_ok=True)
            (repo / path).write_text(text)
            git(repo, "add", "-A")
            git(repo, "commit", "-qm", subject)
            return git(repo, "rev-parse", "HEAD")

        def ids(repo):
            return git(repo, "rev-parse", "HEAD:patches", "HEAD:overlay", "HEAD:upstream").split()

        def install(commit_id, content):
            (tmp / ".active-ren").write_text(json.dumps(
                {"root": str(mine), "branch": "main", "commit": commit_id, "content": content}))

        def ask(*a, ok=True):
            r = subprocess.run([sys.executable, str(SCRIPT), str(tmp), *a], capture_output=True, text=True)
            assert (r.returncode == 0) == ok, r.stderr
            return json.loads(r.stdout) if ok else r.stdout

        git(tmp, "init", "-q", "--bare", str(far))
        git(tmp, "clone", "-q", str(far), str(mine))
        for name in ("patches", "overlay", "upstream"):
            (mine / name).mkdir()
            (mine / name / "a").write_text("one\n")
        first = commit(mine, "README.md", "one\n", "feat: first")
        git(mine, "push", "-q", "origin", "main")
        git(tmp, "clone", "-q", str(far), str(other))
        install(first, ids(mine))
        out = ask()
        assert out["head"] == first and out["ahead"] == 0, out

        # Docs are no update; a patch is, and only it is listed.
        docs = commit(other, "README.md", "two\n", "docs: readme")
        git(other, "push", "-q")
        assert ask()["head"] == first
        second = commit(other, "patches/a", "two\n", "design: a patch\n\nwhy")
        git(other, "push", "-q")
        refs = git(mine, "for-each-ref")
        out = ask()
        assert (out["head"], out["ahead"], out["base"]) == (second, 1, docs), out
        assert out["commits"][0]["subject"] == "design: a patch" and out["commits"][0]["body"] == "why"
        assert git(mine, "for-each-ref") == refs and not (mine / ".git/FETCH_HEAD").exists()

        # Installed first and committed after: the content says it is current, not the commit.
        install(first, ids(other))
        assert ask()["ahead"] == 0
        # The same after the remote's history was rewritten, even once the old commit is gone.
        git(other, "reset", "-q", "--soft", first)
        git(other, "commit", "-qm", "design: all of it")
        git(other, "push", "-qf")
        install("0" * 40, ids(other))
        assert ask()["ahead"] == 0
        # Installed from something the remote never had: an update, how many commits unknown.
        install("0" * 40, [])
        out = ask()
        assert out["head"] == git(other, "rev-parse", "HEAD") and out["ahead"] == 0 and not out["base"], out

        # Commits not pushed yet are no update.
        git(mine, "pull", "-q", "--ff-only")
        ahead = commit(mine, "overlay/a", "mine\n", "feat: not pushed")
        install(ahead, ids(mine))
        assert ask()["head"] == ahead
        assert [c["subject"] for c in ask("--recent=2")["commits"]] == ["feat: not pushed", "design: all of it"]

        # Out of reach: no answer, rather than "up to date".
        git(mine, "remote", "set-url", "origin", str(tmp / "gone"))
        assert ask(ok=False) == ""
    print("check-ren-updates: ok")


if __name__ == "__main__":
    main()
