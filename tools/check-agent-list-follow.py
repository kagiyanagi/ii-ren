#!/usr/bin/env python3
"""A list that follows its end gets there without rebuilding every row, forever.

positionViewAtEnd() on a last row the view has not built makes Qt throw every row
away and rebuild them around a guessed position. An agent turn is built short -- its
text wraps a frame later, once its layout hands it a width -- so the rebuilt row
straddling the top of the view grew, shoved the end out of the view and out of the
cache, and the follow pinned again: a rebuild every other frame, contentY racing
~5000px a time over a blank view, until a scroll broke it off wherever it had got
to. The Scroll to Bottom button was the usual way in, since it only shows when the
end is far enough away not to be built.

None of it has a still frame. Pinned: jumpToEnd() places the end only behind
`itemAtIndex(count - 1)` and otherwise walks at most a page a frame; the follow does not
read `atYEnd` in onContentHeightChanged, which Flickable updates after that signal.
"""
import re
from pathlib import Path

II = Path(__file__).resolve().parent.parent / "build/dots/.config/quickshell/ii"
# Code only: the comments explaining this name the calls they forbid.
LIST = "modules/ii/sidebarPolicies/agent/AgentMessageList.qml"
lv = "\n".join(line for line in (II / LIST).read_text().splitlines()
               if not line.lstrip().startswith(("*", "/*", "//")))
page = (II / "modules/ii/sidebarPolicies/Agent.qml").read_text()


def body(src: str, head: str) -> str:
    start = src.index(head)
    depth, i = 0, src.index("{", start)
    for j in range(i, len(src)):
        depth += {"{": 1, "}": -1}.get(src[j], 0)
        if depth == 0:
            return src[i:j + 1]
    raise AssertionError(f"unterminated block after {head!r}")


jump = body(lv, "function jumpToEnd()")
calls = [m.start() for m in re.finditer(r"positionViewAtEnd\(\)", lv)]
assert len(calls) == 1 and "positionViewAtEnd()" in jump, \
    "AgentMessageList: positionViewAtEnd() must appear once, inside jumpToEnd"
guard = jump.find("itemAtIndex(root.count - 1)")
assert 0 <= guard < jump.index("positionViewAtEnd()"), \
    "AgentMessageList: jumpToEnd reaches positionViewAtEnd() without checking the last row is built"

walk = body(lv, "id: endWalk")
steps = re.findall(r"root\.contentY \+ ([^,)]+)", walk)
assert steps and all(s.strip() == "root.height" for s in steps), \
    f"AgentMessageList: the walk must step at most one page a frame, found {steps}"
assert "!root.followingEnd" in walk, "AgentMessageList: the reader's own scroll no longer ends the walk"

follow = re.search(r"onContentHeightChanged:(.+)", lv).group(1)
assert "atYEnd" not in follow, \
    "AgentMessageList: onContentHeightChanged reads atYEnd, which Flickable has not updated yet when it fires"
assert "Qt.callLater(root.settle)" in follow and "root.jumpToEnd()" in body(lv, "function settle()"), \
    "AgentMessageList: the follow no longer re-pins through jumpToEnd"
assert "positionViewAtEnd" not in page, "Agent: call jumpToEnd(), not positionViewAtEnd()"

print("ok: the end is walked to rather than rebuilt, and the follow is not gated on a stale atYEnd")
