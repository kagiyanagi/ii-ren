// node services/markdownTodo.test.js
// A note that is more than a checklist: heading, prose after the list, mixed
// bullets, an indented subtask, and an extended box that isn't a plain to-do.
const assert = require("assert");
const Md = require("./markdownTodo.js");

const NOTE = [
    "# Chores",
    "",
    "- [ ] renew the library card",
    "* [x] water the plants",
    "  - [ ] and the garden 📅 2026-12-31",
    "- [/] in progress, not ours",
    "- [ ] ",
    "",
    "Notes below the list.",
    "",
].join("\n");
const at = (text, i) => text.split("\n")[i];

const tasks = Md.parse(NOTE);
assert.deepStrictEqual(tasks.map(t => t.content), ["renew the library card", "water the plants", "and the garden"]);
assert.deepStrictEqual(tasks.map(t => t.done), [false, true, false]);
assert.deepStrictEqual(tasks.map(t => t.due), ["", "", "2026-12-31"]);
assert.deepStrictEqual(tasks.map(t => t.line), [2, 3, 4]);

// Toggling twice gives back the file byte for byte.
assert.strictEqual(Md.update(Md.update(NOTE, 3, { done: false }), 3, { done: true }), NOTE);
assert.strictEqual(at(Md.update(NOTE, 3, { done: false }), 3), "* [ ] water the plants");
assert.strictEqual(at(Md.update(NOTE, 4, { done: true }), 4), "  - [x] and the garden 📅 2026-12-31");

// An edit keeps what it was not asked to change.
assert.strictEqual(at(Md.update(NOTE, 4, { content: "the balcony" }), 4), "  - [ ] the balcony 📅 2026-12-31");
assert.strictEqual(at(Md.update(NOTE, 4, { due: "" }), 4), "  - [ ] and the garden");
assert.strictEqual(at(Md.update(NOTE, 2, { due: "2027-01-02" }), 2), "- [ ] renew the library card 📅 2027-01-02");
assert.strictEqual(at(Md.update(NOTE, 2, { content: "two\nlines $1" }), 2), "- [ ] two lines $1");

// An id outlives a tick and a move; twins get one each.
assert.strictEqual(Md.find(Md.update(NOTE, 2, { done: true }), tasks[0].id).done, true);
assert.strictEqual(Md.find("a line above\n" + NOTE, tasks[2].id).line, 5);
assert.strictEqual(new Set(Md.parse("- [ ] a\n- [ ] a\n- [x] a").map(t => t.id)).size, 3);
assert.strictEqual(Md.find(NOTE, "md-gone"), null);

const removed = Md.remove(NOTE, 2);
assert.ok(removed.startsWith("# Chores\n\n*") && removed.includes("Notes below the list."));

// New tasks land after the last checkbox, not after the trailing prose.
const added = Md.append(NOTE, "buy milk", "2027-01-01");
assert.strictEqual(at(added.text, 5), "- [ ] buy milk 📅 2027-01-01");
assert.strictEqual(added.line, 5);
assert.ok(added.text.includes("Notes below the list."));
assert.strictEqual(Md.append("", "first").text, "- [ ] first\n");
assert.strictEqual(Md.append("# Empty note\n", "first").text, "# Empty note\n- [ ] first\n");
assert.strictEqual(Md.append("- [ ] a", "b", "", true).text, "- [ ] a\n- [x] b");

// Windows line ends stay, whichever line is written.
assert.strictEqual(Md.append("- [ ] a\r\nend\r\n", "b").text, "- [ ] a\r\n- [ ] b\r\nend\r\n");
assert.strictEqual(Md.append("x\r\n- [ ] a", "b").text, "x\r\n- [ ] a\r\n- [ ] b");
assert.strictEqual(Md.update("- [ ] a\r\n", 0, { content: "b", done: true }), "- [x] b\r\n");

console.log("markdownTodo.test.js: all assertions passed");
