// node modules/common/models/notesTabs.test.js
const assert = require("assert");
const N = require("./notesTabs.js");

const tab = (title, content = "") => ({ title, icon: "article", content });
const tabs = [tab("Tab 1", "a"), tab("Tab 2", "b"), tab("Tab 3", "c")];

// Deleting returns a new list and leaves the one the widget is still drawing alone.
assert.deepStrictEqual(N.withoutTab(tabs, 1, "Tab 1").map(t => t.title), ["Tab 1", "Tab 3"]);
assert.strictEqual(tabs.length, 3, "the original list is untouched");
assert.deepStrictEqual(N.withoutTab(tabs, 0, "Tab 1").map(t => t.content), ["b", "c"]);
assert.deepStrictEqual(N.withoutTab(tabs, 2, "Tab 1").map(t => t.content), ["a", "b"]);
// The editor always shows a tab, so deleting the last one leaves an empty one.
assert.deepStrictEqual(N.withoutTab([tab("Only", "x")], 0, "Onglet 1"), [tab("Onglet 1")]);
// An index from a stale delegate names nothing: no write at all.
assert.strictEqual(N.withoutTab(tabs, 3, "Tab 1"), null);
assert.strictEqual(N.withoutTab(tabs, -1, "Tab 1"), null);
assert.strictEqual(N.withoutTab(undefined, 0, "Tab 1"), null);

// New tabs are named the way the notes editor names them.
assert.strictEqual(N.nextTabTitle(tabs), "Tab 4");
assert.strictEqual(N.nextTabTitle([]), "Tab 1");
assert.strictEqual(N.nextTabTitle(undefined), "Tab 1");

// Previews drop blank lines and turn "- " lines into check items.
assert.deepStrictEqual(N.previewLines("Shopping\n\n- milk\n  - eggs\n   \nplain  "), [
    { check: false, text: "Shopping" },
    { check: true, text: "milk" },
    { check: true, text: "eggs" },
    { check: false, text: "plain  " },
]);
assert.deepStrictEqual(N.previewLines(""), []);
assert.deepStrictEqual(N.previewLines(undefined), []);
assert.deepStrictEqual(N.previewLines("-not a check"), [{ check: false, text: "-not a check" }]);

console.log("ok: notes delete, naming and preview lines");
