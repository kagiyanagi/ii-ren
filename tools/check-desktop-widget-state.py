#!/usr/bin/env python3
"""The desktop media and notes widgets draw from one shared state each.

Eight media widgets each wired their own player, art, position ticking and
progress maths, and they drifted: two read the raw art url that CoverArt never
fetches (no art for a YouTube video), one never ticked the position (its ring
froze between seeks), one kept a stale player after cycling. Three notes widgets
each kept their own copy of notes.json's tabs; one called a `Notes` singleton that
never existed, so it listed and saved nothing and no screenshot could show why.

Now `MediaPlaybackState` and `NotesList` (modules/common/models/) hold that logic.
This asserts every desktop media and notes widget goes through them instead of
growing its own copy back, and runs their node tests.

    python3 tools/check-desktop-widget-state.py
"""
import re
import subprocess
from pathlib import Path

II = Path(__file__).resolve().parent.parent / "dots/.config/quickshell/ii"
WIDGETS = II / "modules/ii/background/widgets"

# What only MediaPlaybackState may do. A widget that needs one of these adds it there.
MEDIA_COPIES = {
    r"\bColorQuantizer\s*\{": "quantises the art itself (MediaPlaybackState.albumColors)",
    r"\.positionChanged\(\)": "ticks the position itself (MediaPlaybackState.ticking)",
    r"\bMprisController\.(activePlayer|artUrl|activeTrack|isPlaying)\b": "picks its own player (MediaPlaybackState.player)",
    r"\btrackArtUrl\b": "reads the raw art url, which CoverArt never fetches (MediaPlaybackState.artSource)",
    r"\bposition\s*/\s*\S*length\b": "computes its own progress (MediaPlaybackState.progress)",
}
# What only NotesList and NotesPopup may do.
NOTES_COPIES = {
    r"\bNotesService\.(replaceTabs|updateTab|create|tabsData)\b": "edits notes.json itself (NotesList)",
    r"\bPanelWindow\s*\{": "declares its own editor window (NotesPopup)",
    r"\bNotes\.(list|addNote|updateNote|deleteNote)\b": "calls a Notes singleton that does not exist (NotesList)",
}


def code(path):
    return re.sub(r"//[^\n]*", "", path.read_text())


def check(pattern, copies, shared):
    files = sorted(p for p in WIDGETS.rglob("*.qml") if re.fullmatch(pattern, p.name))
    assert files, f"no widget matches {pattern} -- renamed? update this check"
    for path in files:
        src, rel = code(path), path.relative_to(II)
        assert re.search(rf"\b{shared}\s*\{{", src), f"{rel}: does not draw from {shared}"
        for copy, why in copies.items():
            assert not re.search(copy, src), f"{rel}: {why}"
    return len(files)


media = check(r".*MediaWidget\.qml", MEDIA_COPIES, "MediaPlaybackState")
print(f"ok  media: {media} widgets draw from MediaPlaybackState and nothing else", flush=True)
notes = check(r"NotesWidget.*\.qml", NOTES_COPIES, "NotesList")
print(f"ok  notes: {notes} widgets edit through NotesList", flush=True)

for test in ("modules/common/models/mediaPlayback.test.js", "modules/common/models/notesTabs.test.js"):
    subprocess.run(["node", test], cwd=II, check=True)
print("\nall ok")
