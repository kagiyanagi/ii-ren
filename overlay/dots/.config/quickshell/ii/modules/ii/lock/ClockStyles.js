.pragma library

// The lock clock's styles as lists of parts, drawn by LockClockFace. Sizes are screen pixels
// at 1080 high; x counts from the middle, y from the top of the style's own box to a part's
// middle. `h` and `w` are that box, `gap` the room under it, `date: true` says the style
// shows the date itself.
//
// A part: { id, kind, v, s, x, y } and, when they differ from the defaults below,
//   a     "l" | "c" | "r": which edge of the text sits on x
//   w wd r  weight, width and roundness of the letters
//   c     "main" | "accent" | "soft" | "inverse"
//   sp op rot font   letter spacing (em), opacity, rotation, "title" | "mono" | "expressive"
// kinds: time ("HM" "H" "M" "S" "AP", one digit "h1" "h2" "m1" "m2", or a Qt format), date (a Qt
// format), text (with {tokens}), week, and the figures: rect, shape, ring, bar, dial, hand.
// Weights and widths keep to a few values: each new pair makes Qt open the font again.
var DEFAULTS = { a: "c", w: 550, wd: 100, r: 100, c: "main", sp: -0.02, op: 1, rot: 0, font: "title" };

var STYLES = [
    { id: "line", name: "Default", w: 600, h: 144, gap: 76, parts: [
        { id: "time", kind: "time", v: "HM", s: 208, x: 0, y: 72 } ] },
    { id: "stack", name: "Stacked", w: 330, h: 392, parts: [
        { id: "hours", kind: "time", v: "H", s: 250, x: 0, y: 98, w: 700, sp: -0.04 },
        { id: "minutes", kind: "time", v: "M", s: 250, x: 0, y: 294, w: 700, sp: -0.04 } ] },
    { id: "contrast", name: "Contrast", w: 330, h: 392, parts: [
        { id: "hours", kind: "time", v: "H", s: 250, x: 0, y: 98, w: 900, sp: -0.04 },
        { id: "minutes", kind: "time", v: "M", s: 250, x: 0, y: 294, w: 100, c: "accent", sp: -0.04 } ] },
    { id: "thin", name: "Hairline", w: 640, h: 200, parts: [
        { id: "time", kind: "time", v: "HM", s: 240, x: 0, y: 100, w: 100, sp: -0.03 } ] },
    { id: "wide", name: "Wide", w: 720, h: 140, parts: [
        { id: "time", kind: "time", v: "HM", s: 168, x: 0, y: 70, w: 900, wd: 151 } ] },
    { id: "tall", name: "Tall", w: 520, h: 290, parts: [
        { id: "time", kind: "time", v: "HM", s: 380, x: 0, y: 145, wd: 25, sp: 0 } ] },
    { id: "poster", name: "Poster", w: 420, h: 510, parts: [
        { id: "hours", kind: "time", v: "H", s: 340, x: 0, y: 125, w: 900, sp: -0.06 },
        { id: "minutes", kind: "time", v: "M", s: 340, x: 0, y: 385, w: 900, c: "accent", sp: -0.06 } ] },
    { id: "diagonal", name: "Diagonal", w: 520, h: 330, parts: [
        { id: "hours", kind: "time", v: "H", s: 240, x: -120, y: 90, w: 700 },
        { id: "minutes", kind: "time", v: "M", s: 240, x: 120, y: 240, w: 700, c: "accent" } ] },
    { id: "overlap", name: "Overlap", w: 560, h: 320, parts: [
        { id: "hours", kind: "time", v: "H", s: 320, x: -110, y: 120, w: 900, c: "accent", op: 0.5, sp: -0.05 },
        { id: "minutes", kind: "time", v: "M", s: 320, x: 110, y: 200, w: 900, sp: -0.05 } ] },
    { id: "raised", name: "Raised minutes", w: 540, h: 226, parts: [
        { id: "hours", kind: "time", v: "H", s: 300, x: 40, y: 113, a: "r", w: 700, sp: -0.05 },
        { id: "minutes", kind: "time", v: "M", s: 124, x: 62, y: 52, a: "l", c: "accent" },
        { id: "day", kind: "date", v: "dddd", s: 44, x: 66, y: 178, a: "l" } ] },
    { id: "seconds", name: "With seconds", w: 700, h: 208, parts: [
        { id: "time", kind: "time", v: "HM", s: 208, x: 212, y: 104, a: "r" },
        { id: "seconds", kind: "time", v: "S", s: 76, x: 228, y: 58, a: "l", c: "accent" } ] },
    { id: "pill", name: "Pill", w: 560, h: 204, parts: [
        { id: "pill", kind: "rect", x: 0, y: 102, bw: 560, bh: 204, rad: 102 },
        { id: "time", kind: "time", v: "HM", s: 156, x: 0, y: 102, w: 700, c: "inverse" } ] },
    { id: "tiles", name: "Twin tiles", w: 472, h: 228, parts: [
        { id: "tile1", kind: "rect", x: -122, y: 114, bw: 228, bh: 228, rad: 56 },
        { id: "tile2", kind: "rect", x: 122, y: 114, bw: 228, bh: 228, rad: 56, c: "soft" },
        { id: "hours", kind: "time", v: "H", s: 146, x: -122, y: 114, w: 700, c: "inverse" },
        { id: "minutes", kind: "time", v: "M", s: 146, x: 122, y: 114, w: 700, c: "inverse" } ] },
    { id: "shapes", name: "Shapes", w: 540, h: 272, parts: [
        { id: "shape1", kind: "shape", v: "Cookie9Sided", x: -130, y: 136, bw: 272, bh: 272 },
        { id: "shape2", kind: "shape", v: "Clover8Leaf", x: 130, y: 136, bw: 272, bh: 272, c: "soft" },
        { id: "hours", kind: "time", v: "H", s: 124, x: -130, y: 136, w: 700, c: "inverse" },
        { id: "minutes", kind: "time", v: "M", s: 124, x: 130, y: 136, w: 700, c: "inverse" } ] },
    { id: "badge", name: "Cookie", w: 340, h: 340, parts: [
        { id: "shape1", kind: "shape", v: "Cookie12Sided", x: 0, y: 170, bw: 340, bh: 340 },
        { id: "hours", kind: "time", v: "H", s: 140, x: 0, y: 116, w: 900, c: "inverse" },
        { id: "minutes", kind: "time", v: "M", s: 140, x: 0, y: 226, w: 300, c: "inverse" } ] },
    { id: "flip", name: "Four tiles", w: 600, h: 200, parts: [
        { id: "tile1", kind: "rect", x: -231, y: 100, bw: 138, bh: 200, rad: 32, op: 0.18 },
        { id: "tile2", kind: "rect", x: -85, y: 100, bw: 138, bh: 200, rad: 32, op: 0.18 },
        { id: "tile3", kind: "rect", x: 85, y: 100, bw: 138, bh: 200, rad: 32, op: 0.18 },
        { id: "tile4", kind: "rect", x: 231, y: 100, bw: 138, bh: 200, rad: 32, op: 0.18 },
        { id: "digit1", kind: "time", v: "h1", s: 160, x: -231, y: 100, w: 700 },
        { id: "digit2", kind: "time", v: "h2", s: 160, x: -85, y: 100, w: 700 },
        { id: "digit3", kind: "time", v: "m1", s: 160, x: 85, y: 100, w: 700 },
        { id: "digit4", kind: "time", v: "m2", s: 160, x: 231, y: 100, w: 700 } ] },
    { id: "dots", name: "Dots", w: 660, h: 208, parts: [
        { id: "hours", kind: "time", v: "H", s: 230, x: -44, y: 104, a: "r", w: 700, sp: -0.04 },
        { id: "minutes", kind: "time", v: "M", s: 230, x: 44, y: 104, a: "l", w: 700, sp: -0.04 },
        { id: "dot1", kind: "rect", x: 0, y: 70, bw: 32, bh: 32, rad: 16, c: "accent" },
        { id: "dot2", kind: "rect", x: 0, y: 138, bw: 32, bh: 32, rad: 16, c: "accent" } ] },
    { id: "ring", name: "Minute ring", w: 340, h: 340, parts: [
        { id: "ring", kind: "ring", v: "minute", x: 0, y: 170, bw: 340, bh: 340, line: 14 },
        { id: "time", kind: "time", v: "HM", s: 104, x: 0, y: 160 },
        { id: "day", kind: "date", v: "dddd", s: 28, x: 0, y: 230, c: "accent" } ] },
    { id: "battery", name: "Battery ring", w: 340, h: 340, parts: [
        { id: "ring", kind: "ring", v: "battery", x: 0, y: 170, bw: 340, bh: 340, line: 14 },
        { id: "time", kind: "time", v: "HM", s: 104, x: 0, y: 160 },
        { id: "level", kind: "text", v: "{battery}", s: 30, x: 0, y: 230, c: "accent" } ] },
    { id: "daybar", name: "Day bar", w: 560, h: 214, parts: [
        { id: "time", kind: "time", v: "HM", s: 190, x: 0, y: 84 },
        { id: "bar", kind: "bar", v: "day", x: 0, y: 202, bw: 440, bh: 16 } ] },
    { id: "dial", name: "Dial", w: 360, h: 360, parts: [
        { id: "dial", kind: "dial", x: 0, y: 180, bw: 360, bh: 360 },
        { id: "hourHand", kind: "hand", v: "hour", x: 0, y: 180, bw: 22, bh: 96 },
        { id: "minuteHand", kind: "hand", v: "minute", x: 0, y: 180, bw: 14, bh: 142, c: "accent" } ] },
    { id: "hands", name: "Hands", w: 300, h: 300, parts: [
        { id: "disc", kind: "rect", x: 0, y: 150, bw: 300, bh: 300, rad: 150, op: 0.18 },
        { id: "hourHand", kind: "hand", v: "hour", x: 0, y: 150, bw: 34, bh: 84 },
        { id: "minuteHand", kind: "hand", v: "minute", x: 0, y: 150, bw: 34, bh: 122, c: "accent" } ] },
    { id: "dayname", name: "Day name", w: 720, h: 206, date: true, parts: [
        { id: "day", kind: "date", v: "dddd", s: 148, x: 0, y: 66, w: 900 },
        { id: "line", kind: "text", v: "{time}, {d MMMM}", s: 56, x: 0, y: 176, c: "accent" } ] },
    { id: "bigdate", name: "Big date", w: 660, h: 236, date: true, parts: [
        { id: "date", kind: "date", v: "d", s: 300, x: 0, y: 118, a: "r", w: 900, c: "accent", sp: -0.06 },
        { id: "day", kind: "date", v: "dddd", s: 46, x: 30, y: 28, a: "l" },
        { id: "month", kind: "date", v: "MMMM", s: 46, x: 30, y: 84, a: "l" },
        { id: "time", kind: "time", v: "HM", s: 116, x: 28, y: 178, a: "l", w: 700 } ] },
    { id: "calendar", name: "Calendar page", w: 660, h: 220, date: true, parts: [
        { id: "page", kind: "rect", x: -230, y: 110, bw: 200, bh: 220, rad: 48 },
        { id: "month", kind: "date", v: "MMM", s: 40, x: -230, y: 46, c: "inverse" },
        { id: "date", kind: "date", v: "d", s: 124, x: -230, y: 134, w: 900, c: "inverse" },
        { id: "time", kind: "time", v: "HM", s: 150, x: -100, y: 84, a: "l" },
        { id: "day", kind: "date", v: "dddd", s: 44, x: -92, y: 186, a: "l", c: "accent" } ] },
    { id: "list", name: "Three lines", w: 560, h: 246, date: true, parts: [
        { id: "day", kind: "date", v: "dddd", s: 78, x: -250, y: 36, a: "l", w: 700 },
        { id: "date", kind: "date", v: "d MMMM", s: 78, x: -250, y: 124, a: "l", w: 700, c: "accent" },
        { id: "time", kind: "time", v: "HM", s: 78, x: -250, y: 212, a: "l", w: 700 } ] },
    { id: "side", name: "Side label", w: 420, h: 340, parts: [
        { id: "day", kind: "date", v: "dddd", s: 44, x: -178, y: 170, rot: -90, c: "accent" },
        { id: "hours", kind: "time", v: "H", s: 220, x: 20, y: 84, w: 700, sp: -0.04 },
        { id: "minutes", kind: "time", v: "M", s: 220, x: 20, y: 256, w: 700, sp: -0.04 } ] },
    { id: "week", name: "Week", w: 560, h: 240, parts: [
        { id: "time", kind: "time", v: "HM", s: 190, x: 0, y: 84 },
        { id: "week", kind: "week", s: 28, x: 0, y: 212 } ] },
    { id: "greeting", name: "Greeting", w: 660, h: 246, parts: [
        { id: "hello", kind: "text", v: "{greeting}, {user}", s: 54, x: 0, y: 28, c: "accent" },
        { id: "time", kind: "time", v: "HM", s: 190, x: 0, y: 160 } ] },
    { id: "echo", name: "Echo", w: 900, h: 270, parts: [
        { id: "back", kind: "time", v: "HM", s: 360, x: 0, y: 135, w: 900, op: 0.22, sp: -0.05 },
        { id: "time", kind: "time", v: "HM", s: 132, x: 0, y: 135, w: 700 } ] },
    { id: "mono", name: "Terminal", w: 560, h: 200, date: true, parts: [
        { id: "time", kind: "time", v: "HM", s: 160, x: 0, y: 72, font: "mono", sp: -0.04 },
        { id: "date", kind: "text", v: "{yyyy-MM-dd} {ddd}", s: 38, x: 0, y: 178, font: "mono", c: "accent", sp: 0 } ] }
];

var CUSTOM_START = [
    { id: "e1", kind: "time", v: "HM", s: 180, x: 0, y: 90 },
    { id: "e2", kind: "date", v: "dddd, d MMMM", s: 40, x: 0, y: 208, c: "accent" }
];

var TIME_FORMATS = ["HM", "H", "M", "S", "AP", "h:mm ap", "HH:mm:ss"];
var DATE_FORMATS = ["dddd, d MMMM", "ddd, d MMM", "dddd", "d MMMM", "MMMM", "d", "dd/MM/yyyy", "yyyy-MM-dd"];
var TEXT_TOKENS = ["{greeting}", "{user}", "{battery}", "{weather}", "{time}", "{dddd}"];

function byId(id) {
    for (var i = 0; i < STYLES.length; i++)
        if (STYLES[i].id === id)
            return STYLES[i];
    return STYLES[0];
}

// Config lists keep their length across QML but not the Array brand: walk, never .map.
function toArray(list) {
    var out = [];
    for (var i = 0; list && i < list.length; i++)
        out.push(list[i]);
    return out;
}

function get(part, key) {
    var value = part ? part[key] : undefined;
    return value === undefined ? DEFAULTS[key] : value;
}

function customParts(elements) {
    var parts = toArray(elements);
    return parts.length > 0 ? parts : CUSTOM_START;
}

// { w, h, date, parts, top } for any style that is drawn from parts. The user's own has no
// box of its own: it is measured from where its parts stand, `top` being the highest one.
function resolve(id, elements, edits) {
    if (id !== "custom")
        return byId(id);
    var parts = customParts(elements);
    var half = 200;
    var top = Infinity;
    var bottom = -Infinity;
    for (var i = 0; i < parts.length; i++) {
        var p = parts[i];
        var e = editFor(edits, "custom", p.id) || {};
        if (e.hide)
            continue;
        var figure = p.bw !== undefined;
        var size = figure ? (e.size || 1) : (e.size || p.s);
        var x = p.x + (e.x || 0);
        var y = p.y + (e.y || 0);
        var tall = figure ? p.bh * size / 2 : size * 0.4;
        top = Math.min(top, y - tall);
        bottom = Math.max(bottom, y + tall);
        half = Math.max(half, Math.abs(x) + (figure ? p.bw * size / 2 : size * 1.2));
    }
    if (bottom < top)
        top = bottom = 0;
    // It shows the date itself as soon as one of its parts is a date.
    return { id: "custom", w: half * 2, h: Math.max(60, bottom - top), top: top, parts: parts,
        date: parts.some(function (p) { return p.kind === "date"; }) };
}

function editFor(edits, style, id) {
    for (var i = 0; edits && i < edits.length; i++)
        if (edits[i].style === style && edits[i].id === id)
            return edits[i];
    return null;
}

// The list with one part's change merged in; `change: null` takes the part's changes away.
function withEdit(edits, style, id, change) {
    var out = toArray(edits).filter(function (e) { return e.style !== style || e.id !== id; });
    if (change)
        out.push(Object.assign({ style: style, id: id }, editFor(edits, style, id) || {}, change));
    return out;
}

// A style as parts of the user's own, with the changes made to it: { elements, edits }.
function toCustom(id, elements, edits) {
    var source = id === "custom" ? customParts(elements) : byId(id).parts;
    var rest = toArray(edits).filter(function (e) { return e.style !== "custom"; });
    var mine = toArray(edits).filter(function (e) { return e.style === id; })
        .map(function (e) { return Object.assign({}, e, { style: "custom" }); });
    return { elements: source.map(function (p) { return Object.assign({}, p); }), edits: rest.concat(mine) };
}

// What the editor can add to a clock of one's own.
var NEW_PARTS = {
    time: { kind: "time", v: "HM", s: 160 },
    date: { kind: "date", v: "dddd", s: 48, c: "accent" },
    text: { kind: "text", v: "{greeting}", s: 48, c: "accent" },
    week: { kind: "week", s: 28 },
    rect: { kind: "rect", bw: 240, bh: 160, rad: 48, c: "soft" },
    shape: { kind: "shape", v: "Cookie9Sided", bw: 240, bh: 240, c: "soft" },
    ring: { kind: "ring", v: "minute", bw: 320, bh: 320, line: 14 },
    bar: { kind: "bar", v: "day", bw: 400, bh: 16 },
    dial: { kind: "dial", bw: 320, bh: 320 },
    hand: { kind: "hand", v: "minute", bw: 14, bh: 130, c: "accent" }
};

function isText(part) {
    return !!part && (part.kind === "time" || part.kind === "date" || part.kind === "text" || part.kind === "week");
}

function needsSeconds(parts) {
    for (var i = 0; i < parts.length; i++) {
        var v = String(parts[i].v || "");
        if ((parts[i].kind === "time" && (v === "S" || v.indexOf("ss") !== -1)) || v.indexOf("{ss}") !== -1)
            return true;
    }
    return false;
}
