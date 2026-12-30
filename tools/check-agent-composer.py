#!/usr/bin/env python3
"""What sits around the agent's message box: the two cards it blocks on, the popovers, the chips.

None of it shows in a still frame:
- The popover focuses its card so Escape closes it. Invisible items cannot take focus, and the
  card is at opacity 0 when open() runs, so `visible` has to hold from `shown`.
- Both cards latched their request only `if (root.shown)`, stale inside onRequestChanged: the
  approval card said "wants to run something" over no command, for every agent.
- A question batch replaced mid-answer opened at the old question.
The clamps, the toolbar's in-view guard and the latches are lifted out and run under node.
"""
import json
import re
import subprocess
from pathlib import Path

H = Path(__file__).resolve().parent.parent / "build/dots/.config/quickshell/ii/modules/ii/sidebarPolicies/agent"
pop = (H / "AgentPopover.qml").read_text()
request = (H / "AgentRequestCard.qml").read_text()
sel = (H / "AgentSelectionActions.qml").read_text()
approval = (H / "AgentApprovalCard.qml").read_text()
clarify = (H / "AgentClarifyCard.qml").read_text()
console = (H / "AgentConsole.qml").read_text()


def node(js):
    return json.loads(subprocess.run(["node", "-e", js], capture_output=True, text=True, check=True).stdout)


def prop(src, name):
    m = re.search(rf"^\s*{name}:\s*(.+)$", src, re.M)
    assert m, f"`{name}:` is gone"
    return m.group(1).strip()


def block(src, head):
    """The body of the `{ ... }` that follows `head`."""
    i = src.index(head)
    i = src.index("{", i) + 1
    depth = 1
    for j in range(i, len(src)):
        depth += {"{": 1, "}": -1}.get(src[j], 0)
        if depth == 0:
            return src[i:j]
    raise AssertionError(f"unbalanced after {head!r}")


def card_of(src, ident):
    """The body of the object that declares `id: ident`."""
    i = re.search(rf"\bid:\s*{ident}\b", src).start()
    depth = 0
    while True:
        i -= 1
        depth += {"}": 1, "{": -1}.get(src[i], 0)
        if depth < 0:
            break
    return block(src[i:], "{")


# One recipe: nothing here transcribes the ArrowPopup numbers by hand.
for name, src in (("AgentPopover", pop), ("AgentSelectionActions", sel)):
    assert "ArrowPopupMotion {" in src and "arrowPopupScaleDuration" not in src and "enter: Transition" not in src, \
        f"{name}: the ArrowPopup animation is hand-assembled again; use ArrowPopupMotion"
for name in ("Approval", "Backend", "Effort", "Model", "Usage"):
    assert "\nAgentPopover {" in (H / f"Agent{name}Popover.qml").read_text(), f"Agent{name}Popover: no longer goes through AgentPopover"

# AgentPopover: lies over the page it was built in, focusable on open.
assert not re.search(r"^\s*parent:", pop, re.M), \
    "AgentPopover: a `parent:` binding; CalendarPopup records that one segfaulted the shell on sidebar open"
assert "anchors.fill: parent" in pop, "AgentPopover: the card is no longer bounded by the page, and can leave the input mask"
assert re.search(r"^    visible:\s*root\.shown \|\|", pop, re.M), \
    "AgentPopover: `visible` must hold from `shown`, or the card cannot take focus in open() and Escape closes the sidebar"
assert "Connections {" not in pop, \
    "AgentPopover: a Connections is built while the page incubates, which is where one segfaulted the shell on reload"
assert "Keys.onEscapePressed: root.close()" in pop

# The popover card stays in the panel, centred on the opener whenever it fits.
cx, cy = prop(card_of(pop, "card"), "x"), prop(card_of(pop, "card"), "y")
cw, ch = prop(card_of(pop, "card"), "width"), prop(card_of(pop, "card"), "height")
space = prop(card_of(pop, "card"), "readonly property real space")
got = node(f"""
const out = [];
const gutter = 4, side = 12, bodyLoader = {{implicitHeight: 220}};
for (const [W, H] of [[400, 900], [460, 700], [300, 400]])
  for (const opensUp of [true, false])
    for (let px = 0; px <= W; px += 5)
      for (const py of [30, H / 2, H - 30]) {{
        const root = {{width: W, height: H, opensUp, cardWidth: 340, padding: 8}}, pivot = {{x: px, y: py}};
        const space = {space};
        const width = {cw}, height = {ch};
        out.push({{W, H, px, py, opensUp, width, height, x: px + ({cx}), y: py + ({cy})}});
      }}
console.log(JSON.stringify(out));
""")
for c in got:
    assert 12 - 1e-6 <= c["x"] and c["x"] + c["width"] <= c["W"] - 12 + 1e-6, f"AgentPopover: card leaves the page sideways at {c}"
    half = c["width"] / 2
    fits = 12 <= c["px"] - half and c["px"] + half <= c["W"] - 12
    assert not fits or abs(c["x"] + half - c["px"]) < 1e-6, f"AgentPopover: a card that fits is not centred on its opener at {c}"
    if c["height"] > 0:
        assert 0 <= c["y"] and c["y"] + c["height"] <= c["H"] + 1e-6, f"AgentPopover: card leaves the page's end at {c}"

# Selection toolbar: latched, pivoted, and off when the text is out of view.
assert not re.search(r"^    visible:\s*root\.shown", sel, re.M), \
    "AgentSelectionActions: `visible: shown` again, which deletes the fade-out"
assert re.search(r"onLiveRectChanged:\s*\{\s*if \(root\.showsAt\(root\.liveRect\)\)\s*root\.selectionRect = root\.liveRect", sel), \
    "AgentSelectionActions: the rect is not latched on the new rect, so the exit drags the pivot to the corner"
for name, src in (("AgentRequestCard", request), ("AgentClarifyCard", clarify), ("AgentSelectionActions", sel)):
    for handler in re.findall(r"on(\w+)Changed:\s*\{", src):
        body = block(src, f"on{handler}Changed:")
        if handler != "Shown" and re.search(r"root\.shown(?!\s*=[^=])", body):
            raise AssertionError(f"{name}: on{handler}Changed reads `shown`, which is stale there")
assert sel.count("focusPolicy: Qt.NoFocus") == 3, "AgentSelectionActions: a button takes focus, and the selection it acts on vanishes"
assert "radius: Appearance.rounding.full" in card_of(sel, "toolbar"), "AgentSelectionActions: the toolbar is not a pill"
shows_at = block(sel, "function showsAt(")
shown = prop(sel, "readonly property bool shown")
tx = prop(card_of(sel, "toolbar"), "x")
got = node(f"""
const cases = [[-60, 20, false], [-10, 20, true], [100, 20, true], [490, 20, true], [500, 20, false], [700, 20, false]];
const shown = cases.map(([y, h, _]) => {{ const root = {{selecting: true, height: 500, liveRect: {{y, height: h}}}}; root.showsAt = rect => {{ {shows_at} }}; return {shown}; }});
const xs = [];
for (let px = -40; px <= 460; px += 7) {{ const root = {{edgeMargin: 4, width: 420}}, pivot = {{x: px}}, width = 120; xs.push(px + {tx}); }}
console.log(JSON.stringify({{shown, want: cases.map(c => c[2]), xs}}));
""")
assert got["shown"] == got["want"], f"AgentSelectionActions: in-view guard gave {got['shown']}, want {got['want']}"
assert all(4 - 1e-6 <= x and x + 120 <= 416 + 1e-6 for x in got["xs"]), "AgentSelectionActions: the toolbar leaves the transcript"

# Approval card: the grant for once is the filled one, a refusal is not red, the command can be read and copied.
assert 'solid: modelData === "once"' in approval, "AgentApprovalCard: Allow once is not the filled choice"
assert "colError" not in approval, "AgentApprovalCard: a refusal is red again; it is the safe answer"
cmd = card_of(approval, "commandText")
assert "readOnly: true" in cmd and "selectByMouse: true" in cmd, "AgentApprovalCard: the command can no longer be selected"

# Clarify card: a replaced batch starts over; rows, not chips.
reset = block(clarify, "onLatchedChanged:")
answer = block(clarify, "function answer(")
got = node(f"""
const answered = [];
const AgentService = {{ respondToClarify: (t, q) => answered.push([t, q]) }};
const answerField = {{ text: "draft" }};
const root = {{ shown: false, request: null, latched: null, questionIndex: 0, selected: [], questions: [1, 2, 3], isBatch: true, questionId: "q" }};
function answer(text) {{ {answer} }}
root.questionIndex = 2; root.selected = ["x"];
root.request = {{ questions: [1, 2] }};
(function () {{ {reset} }})();
const afterReplace = [root.questionIndex, root.selected.length, answerField.text];
answer("a");
const afterAnswer = root.questionIndex;
console.log(JSON.stringify({{afterReplace, afterAnswer}}));
""")
assert got["afterReplace"] == [0, 0, ""], f"AgentClarifyCard: a replaced batch opens at {got['afterReplace']}, not its first question"
assert got["afterAnswer"] == 1, "AgentClarifyCard: answering a batch no longer walks to the next question"
assert re.search(r"onCurrentChanged:\s*root\.focusIfTyped\(\)", clarify), "AgentClarifyCard: a typed-only question no longer takes the caret"

# Approval card: the first request is latched though `shown` is still false.
latch = block(request, "onRequestChanged:")
got = node(f"""
const root = {{ shown: false, request: {{ command: "ls", choices: ["once", "session", "deny"] }}, latched: null }};
(function () {{ {latch} }})();
const first = root.latched?.command ?? null;
root.shown = true; root.request = null;
(function () {{ {latch} }})();
console.log(JSON.stringify([first, root.latched?.command ?? null]));
""")
assert got == ["ls", "ls"], f"AgentRequestCard: latched {got}; the card draws without its command"

# The cards are fed by server->client requests: a frame with an id AND a method.
# Routed as a reply, a request would be dropped and no card would open; the old
# `clarify.request` / `approval.request` events and `clarify.respond` are gone.
svc = (H.parents[3] / "services/AgentService.qml").read_text()
connection = (H.parents[3] / "services/agent/AgentConnection.qml").read_text()
routed = node(f"""
const log = [];
const root = {{ _pendingCalls: {{ "ii-1": (result, error) => log.push(["reply", result.ok, error]) }},
    requestReceived: frame => log.push(["request", frame.method]), eventReceived: params => log.push(["event", params.type]) }};
const handle = function (frame) {{ {block(connection, "function _handleFrame(")} }};
handle({{ id: "ii-1", method: "approval", params: {{}} }});
handle({{ id: "ii-1", result: {{ ok: 1 }} }});
handle({{ method: "event", params: {{ type: "ready" }} }});
console.log(JSON.stringify(log));
""")
assert routed == [["request", "approval"], ["reply", 1, None], ["event", "ready"]], \
    f"AgentConnection: a server request (clarify, approval) is taken for a reply and dropped: {routed}"
assert '"clarify.respond"' not in svc and '"approval.request"' not in svc, "AgentService: the pre-server-request protocol is back"
assert '"clarify.lock"' in svc and 'case "request.cancel"' in svc, "AgentService: batch answers or withdrawals are not handled"

# Attachment chips: a token is one character to the editor. Backspace into it takes
# all of it (and unstages it); typing inside it lands after it. A half-deleted token
# is text the model reads and a chip nobody can remove.
chips = (H / "AgentAttachmentChips.qml").read_text()
got = node(f"""
const T = "\\u2063\\u2007\\u2007\\u2007image.png\\u2063";
const AgentService = {{ composerMarkers: {{ [T]: {{}} }} }};
const dropped = [];
AgentService.dropMarker = t => dropped.push(t);
const Qt = {{ callLater: f => f() }};
const target = {{ text: "", cursorPosition: 0 }};
const root = {{ target, previous: "", layoutRects() {{}} }};
root.tokenRanges = function (text) {{ {block(chips, "function tokenRanges(")} }};
root.onEdit = function () {{ {block(chips, "function onEdit(")} }};
function edit(before, after, cursor) {{ root.previous = before; target.text = after; target.cursorPosition = cursor ?? 0; root.onEdit(); return target.text; }}
const base = "look at " + T + " now";
const back = edit(base, base.slice(0, 8 + T.length - 1) + base.slice(8 + T.length));
const droppedAfterBack = dropped.length;
const typed = edit(base, base.slice(0, 12) + "x" + base.slice(12));
// Two chips with nothing between them: a backspace after the first must take the
// first, though a bare diff lines the deletion up with the second one's opening.
const U = "\\u2063\\u2007\\u2007\\u2007tool.py\\u2063";
AgentService.composerMarkers[U] = {{}};
dropped.length = 0;
const pair = "a " + T + U + " b";
const cut = 2 + T.length - 1;
const adjacent = edit(pair, pair.slice(0, cut) + pair.slice(cut + 1), cut);
console.log(JSON.stringify({{ back, droppedAfterBack, typed, T, U, adjacent, droppedAdjacent: dropped }}));
""")
assert got["back"] == "look at  now" and got["droppedAfterBack"] == 1, \
    f"AgentAttachmentChips: a backspace into a chip left {got['back']!r} and unstaged {got['droppedAfterBack']}"
assert got["typed"] == "look at " + got["T"] + "x now", f"AgentAttachmentChips: typing inside a chip broke it: {got['typed']!r}"
assert got["adjacent"] == "a " + got["U"] + " b" and got["droppedAdjacent"] == [got["T"]], \
    f"AgentAttachmentChips: a backspace after one chip took its neighbour: {got['adjacent']!r}, unstaged {got['droppedAdjacent']!r}"

# A sent bubble draws the same chips: the reference the model read becomes an
# icon and the name, bracketed for InlineCode's pill. Never an inline `<img>`:
# Qt breaks a line after one whatever joins it to the name.
message = (H / "AgentMessage.qml").read_text()
got = node(f"""
const Appearance = {{ font: {{ pixelSize: {{ normal: 16 }}, family: {{ iconMaterial: "Material Symbols Rounded" }} }} }};
const root = {{ chipGap: 8 }};
function withChips(content, attachments) {{ {block(message, "function withChips(")} }}
const items = [
    {{ kind: "image", name: "shot 1.png", send: "[Image: shot 1.png]", thumb: "/tmp/shot 1.png", icon: "image" }},
    {{ kind: "file", name: "notes_a.txt", send: "@file:notes_a.txt", thumb: "", icon: "description" }},
    {{ kind: "file", name: "gone.txt", send: "@file:gone.txt", thumb: "", icon: "description" }}
];
console.log(JSON.stringify({{
    out: withChips("look [Image: shot 1.png] and @file:notes_a.txt now", items),
    plain: withChips("no refs here", items)
}}));
""")
out = got["out"]
assert "[Image:" not in out and "@file:" not in out, f"AgentMessage.withChips: a reference is left as text: {out!r}"
assert out.count("\u2063") == 4, f"AgentMessage.withChips: each chip needs its pair of U+2063 for the pill: {out!r}"
assert "<img" not in out and ">image</span>" in out, f"AgentMessage.withChips: a chip holds an inline picture, which a wrap splits off its name: {out!r}"
assert "notes\\_a" in out, f"AgentMessage.withChips: a name's markdown is not escaped, `a_b_c` renders as emphasis: {out!r}"
assert got["plain"] == "no refs here", "AgentMessage.withChips: a turn without its references changed"
got = node(f"""
const Appearance = {{ font: {{ pixelSize: {{ normal: 16 }}, family: {{ iconMaterial: "Material Symbols Rounded" }} }} }};
const root = {{ chipGap: 8 }};
function withChips(content, attachments) {{ {block(message, "function withChips(")} }}
const item = {{ kind: "file", name: "a.txt", send: "@file:a.txt", thumb: "", icon: "description" }};
console.log(JSON.stringify({{ start: withChips("@file:a.txt then", [item]), mid: withChips("see @file:a.txt", [item]) }}));
""")
assert got["start"].startswith("\u2063&nbsp;"), f"AgentMessage.withChips: a chip opening the turn is indented: {got['start']!r}"
assert got["mid"].startswith('se<span style="letter-spacing:4px;">e</span> \u2063&nbsp;'), \
    f"AgentMessage.withChips: the word before a chip is not spaced off it: {got['mid']!r}"

# A plain TextArea hands U+00A0 back as a space, so a token holding one read as
# an edit inside it and was deleted: a second paste of one name never stayed.
assert "\\u00a0" not in block((H.parents[3] / "services/agent/AgentComposer.qml").read_text(), "function _addMarker("), \
    "AgentComposer._addMarker: a token holds U+00A0, which the composer reads back as a plain space"

# node runs these, but the shell's JS engine has no matchAll, flatMap, flat,
# replaceAll or at: one of them threw on every resumed chat and emptied it.
service_files = ["services/AgentService.qml"] + sorted(str(f.relative_to(H.parents[3])) for f in (H.parents[3] / "services/agent").iterdir()
                                                     if f.suffix in (".qml", ".js") and not f.name.endswith(".test.js"))
for name in (*service_files, "modules/ii/sidebarPolicies/agent/AgentAttachmentChips.qml",
             "modules/ii/sidebarPolicies/agent/AgentAttachmentStrip.qml", "modules/ii/sidebarPolicies/agent/AgentMessage.qml"):
    found = re.findall(r"\.(matchAll|flatMap|flat|replaceAll|at)\(", (H.parents[3] / name).read_text())
    assert not found, f"{name}: {sorted(set(found))} do not exist in the shell's JS engine"

# A resumed turn rebuilds its chips from the text that was sent, which is each
# chip's `send` -- the agent stores exactly what it was given.
svc_text = (H.parents[3] / "services/agent/AgentComposer.qml").read_text()
got = node(f"""
const FileUtils = {{
    fileNameForPath: p => p.split("/").pop(),
    folderNameForPath: p => p.replace(/\\/$/, "").split("/").pop()
}};
const root = {{ iconForFile: n => n.endsWith(".py") ? "code" : "draft" }};
root._marker = function (kind, name, send, paths) {{ {block(svc_text, "function _marker(")} }};
root.restoredTurn = function (body) {{ {block(svc_text, "function restoredTurn(")} }};
const body = "look [Image: shot.png] at @file:/x/tool-5.py and @file:/x/tool-5.py @folder:\\"/tmp/my dir\\" now\\n";
console.log(JSON.stringify(root.restoredTurn(body)));
""")
assert got["text"] == 'look [Image: shot.png] at @file:/x/tool-5.py and @file:/x/tool-5.py @folder:"/tmp/my dir" now', \
    f"AgentComposer.restoredTurn: the bubble is not the text that was sent: {got['text']!r}"
kinds = [(a["kind"], a["name"], a["thumb"]) for a in got["attachments"]]
assert kinds == [("image", "shot.png", ""), ("file", "tool-5.py", ""), ("folder", "my dir", "")], \
    f"AgentComposer.restoredTurn: a chip is missing, doubled or misread: {kinds}"

# Each file type's icon must exist in the older Material Symbols build, the one Qt
# resolves the family to; a missing ligature renders as its name, not an icon.
utils = (H.parents[3] / "services/agent/AgentComposer.qml").read_text()
icons = set(re.findall(r'\["(\w+)", "[\w ]+"\]', block(utils, "function iconForFile(")))
icons.add("draft")
old_font = next(Path("/usr/share/fonts/ii-sddm-theme-fonts/MaterialSymbols").glob("MaterialSymbolsRounded*.ttf"), None) \
    if Path("/usr/share/fonts/ii-sddm-theme-fonts/MaterialSymbols").is_dir() else None
if old_font:
    from fontTools.ttLib import TTFont
    ligatures = set()
    def walk(st):
        if st is None:
            return
        if hasattr(st, "ExtSubTable"):
            return walk(st.ExtSubTable)
        for first, ligs in getattr(st, "ligatures", {}).items():
            for lig in ligs:
                ligatures.add("".join([first] + list(lig.Component)).replace("underscore", "_"))
    for lookup in TTFont(old_font)["GSUB"].table.LookupList.Lookup:
        for st in lookup.SubTable:
            walk(st)
    missing = sorted(icons - ligatures)
    assert not missing, f"AgentComposer.iconForFile: not in the Material Symbols build Qt loads: {missing}"

print("ok: the cards latch their request, the popovers stay on the page, and a chip is one character to the editor")
