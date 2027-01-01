#!/usr/bin/env python3
"""Gate for ./ren: build, export, rebuild, bump and a conflict, against a toy p3.

Runs the real ren in a throwaway superproject whose upstream is a local git repo, so
it needs no network. It asserts what the workflow promises: a round trip leaves the
patches byte-identical, a new file lands in overlay/ and not in a patch, work not yet
exported is never thrown away, a conflicting bump stops on the right patch and resumes
with git am --continue, and an overlay path p3 starts shipping stops the build.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REN = Path(__file__).resolve().parent.parent / "ren"
A = "".join(f"{n}\n" for n in ["one", "two", "three", "four", "five", "six", "seven", "eight"])


def sh(*args, cwd, ok=True):
    r = subprocess.run(args, cwd=cwd, capture_output=True, text=True)
    if (r.returncode == 0) != ok:
        raise AssertionError(f"{' '.join(map(str, args))}: exit {r.returncode}\n{r.stdout}{r.stderr}")
    return r.stdout + r.stderr


def put(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def main():
    tmp = Path(tempfile.mkdtemp(prefix="check-ren-"))
    put(tmp / "gitconfig", "[init]\n\tdefaultBranch = main\n")
    os.environ.update(GIT_CONFIG_GLOBAL=str(tmp / "gitconfig"), GIT_CONFIG_NOSYSTEM="1",
                      GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t.invalid",
                      GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t.invalid")
    try:
        p3, sup = tmp / "p3", tmp / "ii-ren"
        build, patches = sup / "build", sup / "patches"
        git = lambda *a, cwd=p3, ok=True: sh("git", *a, cwd=cwd, ok=ok)
        ren = lambda *a, ok=True: sh(sys.executable, str(sup / "ren"), *a, cwd=sup, ok=ok)
        snapshot = lambda: {p.relative_to(sup): p.read_bytes() for p in patches.rglob("*") if p.is_file()}

        put(p3 / "a.txt", A)
        put(p3 / "dir/b.txt", "b\n")
        p3.mkdir(exist_ok=True)
        git("init", "-q")
        git("add", "-A")
        git("commit", "-qm", "p3: first")
        sup.mkdir()
        shutil.copy2(REN, sup / "ren")
        git("init", "-q", cwd=sup)
        git("commit", "-q", "--allow-empty", "-m", "ours: start", cwd=sup)
        git("clone", "-q", str(p3), "upstream", cwd=sup)

        # An empty series builds p3 exactly as pinned.
        ren("build")
        assert (build / "a.txt").read_text() == A

        # Commits in build/ become patches; a new file becomes overlay, not patch.
        put(build / "a.txt", A.replace("five", "five ours"))
        put(build / "dir/new.txt", "new\n")
        git("add", "-A", cwd=build)
        git("commit", "-qm", "design: tweak a", cwd=build)
        put(build / "dir/b.txt", "b ours\n")
        git("commit", "-qam", "fixes: b", cwd=build)
        ren("export")
        assert (patches / "series").read_text().splitlines()[-2:] == ["design/tweak-a.patch", "fixes/b.patch"]
        assert (sup / "overlay/dir/new.txt").read_text() == "new\n"
        assert "new.txt" not in (patches / "design/tweak-a.patch").read_text()

        # Rebuilding and exporting again changes nothing.
        before = snapshot()
        ren("build")
        assert (build / "a.txt").read_text() == A.replace("five", "five ours")
        assert (build / "dir/new.txt").read_text() == "new\n"
        ren("export")
        assert snapshot() == before

        # Work not yet exported is refused, unless --force.
        put(build / "a.txt", "dirty\n")
        assert "uncommitted changes" in ren("build", ok=False)
        git("commit", "-qam", "scratch", cwd=build)
        assert "not written back" in ren("build", ok=False)
        ren("build", "--force")
        assert (build / "a.txt").read_text() == A.replace("five", "five ours")

        # A bump that edits the patch's context lines still applies, by 3-way merge.
        put(p3 / "a.txt", A.replace("three", "three theirs"))
        git("commit", "-qam", "p3: second")
        ren("bump")
        assert (build / "a.txt").read_text() == A.replace("three", "three theirs").replace("five", "five ours")
        assert sh("git", "rev-parse", "HEAD", cwd=sup / "upstream") == git("rev-parse", "HEAD")

        # A colliding bump stops on the patch that broke and resumes with git am.
        put(p3 / "a.txt", A.replace("three", "three theirs").replace("five", "five theirs"))
        git("commit", "-qam", "p3: third")
        assert "patches/design/tweak-a.patch no longer applies" in ren("bump", ok=False)
        assert "middle of a git rebase-apply" in ren("build", ok=False)
        put(build / "a.txt", A.replace("three", "three theirs").replace("five", "five ours"))
        git("add", "a.txt", cwd=build)
        git("am", "--continue", cwd=build)
        assert (build / "dir/b.txt").read_text() == "b ours\n"
        ren("export")
        assert "-five theirs\n+five ours" in (patches / "design/tweak-a.patch").read_text()
        ren("build")
        assert (build / "a.txt").read_text() == A.replace("three", "three theirs").replace("five", "five ours")

        assert "patches/design/tweak-a.patch: a.txt" in ren("which", "a.txt")
        assert "overlay/dir/new.txt" in ren("which", "new.txt")

        # Installing replaces the shell, so never behind a locked screen, which it draws.
        put(build / "setup-ii-p3drovfx.sh", "echo installed\n")
        hyprctl = tmp / "bin/hyprctl"
        os.environ["PATH"] = f"{hyprctl.parent}:{os.environ['PATH']}"
        # Stand-ins for what the shell needs, so the gate does not depend on this machine's own.
        def has(name, says):
            put(tmp / "bin" / name, f"#!/bin/sh\necho '{says}'\n")
            (tmp / "bin" / name).chmod(0o755)
        has("Hyprland", "Hyprland 0.57.2 built from branch v0.57.2")
        has("matugen", "matugen 4.1.0")
        for answer, locked in (('{"locked": true}', True), ('{"locked": false}', False), ("no such request", False)):
            put(hyprctl, f"#!/bin/sh\necho '{answer}'\n")
            hyprctl.chmod(0o755)
            out = ren("install", ok=not locked)
            assert ("screen is locked" in out) == locked and ("installed" in out.splitlines()) != locked, out
        # Too old a Hyprland or Matugen stops it before anything is touched, a full install too.
        has("Hyprland", "Hyprland 0.56.0 built from branch v0.56.0")
        has("matugen", "matugen 3.9.12")
        for how in ((), ("--fresh",)):
            out = ren("install", *how, ok=False)
            assert "Hyprland is 0.56.0" in out and "Matugen is 3.9.12" in out and "installed" not in out.splitlines(), out
        # Missing, only a full install goes on: it brings them.
        for name, ask in (("Hyprland", "no-such-hyprland"), ("matugen", "no-such-matugen")):
            (sup / "ren").write_text((sup / "ren").read_text().replace(f'("{name}", "--version")', f'("{ask}", "--version")'))
        assert "Hyprland is not installed" in ren("install", ok=False)
        assert "installed" in ren("install", "--fresh").splitlines()
        shutil.copy2(REN, sup / "ren")
        has("Hyprland", "Hyprland 0.57.2 built from branch v0.57.2")
        has("matugen", "matugen 4.1.0")
        # p3's patched Quickshell is offered while another one is in its place, and only then.
        builder = build / "dots/.config/quickshell/ii/scripts/quickshell-build/qs-build.sh"
        for state in ("absent", "current"):
            put(builder, f"[ $1 = check ] && echo {state} || echo builder $1\n")
            out = ren("install").splitlines()
            assert ("builder install" in out) == (state == "absent") and "installed" in out, out
        shutil.rmtree(build / "dots")

        # The installed shell is told which ii-ren it is, and the note is no change in build/.
        ii = build / "dots/.config/quickshell/ii"
        note = lambda: json.loads((ii / ".active-ren").read_text())
        top = lambda *a: git(*a, cwd=sup).strip()
        put(ii / "shell.qml", "ours\n")
        git("add", "-A", cwd=build)
        git("commit", "-qm", "design: a shell", cwd=build)
        ren("install")
        assert note()["content"] == [] and note()["modified"]  # not exported: no commit of ours holds it
        put(sup / ".gitignore", "/build/\n")
        ren("export")
        top("add", "-A")
        top("commit", "-qm", "ours: first")
        ren("install")
        ids = top("rev-parse", "HEAD:patches", "HEAD:overlay", "HEAD:upstream").split()
        assert note()["content"] == ids and not note()["modified"] and note()["commit"] == top("rev-parse", "HEAD")
        assert note()["root"] == str(sup) and git("status", "--porcelain", cwd=build) == ""

        # update pulls, rebuilds and installs; work in build/ not yet exported stops it first.
        far, other = tmp / "far.git", tmp / "other"
        git("clone", "-q", "--bare", str(sup), str(far))
        top("remote", "add", "origin", f"file://u:secret@localhost{far}")
        top("fetch", "-q")
        top("branch", "-q", "--set-upstream-to=origin/main")
        git("clone", "-q", str(far), str(other))
        put(other / "overlay/dir/new.txt", "newer\n")
        git("commit", "-qam", "ours: second", cwd=other)
        git("push", "-q", cwd=other)
        put(build / "a.txt", "dirty\n")
        assert "uncommitted changes" in ren("update", ok=False) and "newer" not in (sup / "overlay/dir/new.txt").read_text()
        git("checkout", "-q", "a.txt", cwd=build)
        assert "installed" in ren("update").splitlines()
        assert (build / "dir/new.txt").read_text() == "newer\n" and note()["commit"] == top("rev-parse", "HEAD")
        assert not note()["modified"] and "secret" not in (ii / ".active-ren").read_text()

        # p3 starting to ship a path the overlay has stops the build by name.
        put(p3 / "dir/new.txt", "theirs\n")
        git("add", "-A")
        git("commit", "-qm", "p3: fourth")
        out = ren("bump", ok=False)
        assert "p3 now ships" in out and "dir/new.txt" in out
        print("check-ren: ok")
    finally:
        shutil.rmtree(tmp)


if __name__ == "__main__":
    main()
