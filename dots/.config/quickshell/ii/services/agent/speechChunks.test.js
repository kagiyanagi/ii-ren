// node services/agent/speechChunks.test.js
const assert = require("assert");
const Chunks = require("./speechChunks.js");
const SpeechMatch = require("../speechMatch.js");

// The read-aloud chunks are slices of the message, newlines kept, so a marker
// stays at the start of its line.
const split = (text, local) => Chunks.split(text, local ?? false, SpeechMatch.formulaPattern());
const sameText = (chunks, text) => chunks.join(" ").replace(/\s+/g, " ") === text.trim().replace(/\s+/g, " ");
const reply = "Here is the plan:\n- read the files first.\n- then write the patch.\n\n" + "Then it is tested again. ".repeat(60);
const chunks = split(reply);
assert.ok(chunks.every(chunk => reply.includes(chunk)), "a chunk is not a slice of the message");
assert.ok(chunks[0].includes("\n- then"), "a list marker lost its line start");
assert.ok(sameText(chunks, reply), "text lost between chunks");
// No cap on how many: the reading asks for them as it reaches them. Capped at
// eight, the rest of a long reply was one part, and the voice fell silent after
// the seventh while all of it was made.
assert.ok(chunks.length > 8, `capped at ${chunks.length} parts`);
assert.ok(chunks.every(chunk => chunk.length < 200), `a part far past the floor: ${chunks.map(c => c.length)}`);

// A list's items seldom end in a full stop: a line where a new block starts is a
// pause too, and a long list is many parts, each from an item's marker.
const list = "These are the changes made to the reader today\n"
    + Array.from({ length: 30 }, (_, i) => `- change number ${i} to the reader, with no stop`).join("\n")
    + "\n\n## Next\n\nNothing else";
const listed = split(list);
assert.ok(sameText(listed, list), "a list: text lost between chunks");
assert.ok(listed.length > 5 && listed.every(part => part.length < 200), `a list in ${listed.length} parts: ${listed.map(p => p.length)}`);
assert.ok(listed.slice(1).every(part => /^(?:- |## )/.test(part)), `a list part not at a block's start: ${JSON.stringify(listed)}`);
// A line wrapped inside a sentence is no pause.
const softWrapped = "This first sentence is long enough on its own to pass the floor that a part has to reach before it is cut. "
    + "The second one runs on well past the floor of a part, a long run of words with no stop in it anywhere, on and on for longer than any part is let be, until the line is wrapped\nhalfway through, and ends here. A third.";
assert.ok(split(softWrapped).every(part => /(?:[.!?]|^)\s*$/.test(part)), `cut at a wrapped line: ${JSON.stringify(split(softWrapped))}`);

// Never through a code block or a formula: a fence cut in two left the next
// chunk opening on its closing ``` and reading the prose after it as code.
const fenced = "Run the build first and wait for it to finish completely. Then:\n```sh\nmake all. make install. make check.\n```\nThat is all of it. Then $a. b = c. d$ holds, and `x. y` too. Done here.";
for (const local of [false, true]) {
    const parts = split(fenced, local);
    assert.ok(sameText(parts, fenced), `text lost between chunks (local: ${local})`);
    for (const part of parts) {
        assert.strictEqual((part.match(/```/g) ?? []).length % 2, 0, `a chunk cuts a fence: ${JSON.stringify(part)}`);
        assert.strictEqual((part.match(/\$/g) ?? []).length % 2, 0, `a chunk cuts a formula: ${JSON.stringify(part)}`);
        assert.strictEqual((part.match(/`/g) ?? []).length % 2, 0, `a chunk cuts inline code: ${JSON.stringify(part)}`);
    }
}

// The local voice: a sentence a part, a long one cut at a clause, every cut at a
// pause. Its parts are asked for a few at a time, so it has no cap on them.
const long = "Sure! I found the problem in the reader of the sidebar. When the next part of a reply is not ready by the time the current one finishes playing, the player decides the reading is over, clears the speaking state, and throws away every part that arrives afterwards. " + "It is fixed now. ".repeat(40);
const local = split(long, true);
assert.ok(sameText(local, long), "local: text lost between chunks");
assert.ok(local.length > 8, `local: capped at ${local.length} parts`);
assert.ok(local[0].startsWith("Sure! I found") && local[0].endsWith("sidebar."), `local: the opening part is the first sentences: ${local[0]}`);
for (const part of local)
    assert.ok(/[.!?,;:]$/.test(part.trim()), `local: cut away from a pause: ${JSON.stringify(part)}`);
assert.ok(local.every(part => part.length <= 120), `local: a part past 120 characters: ${local.map(p => p.length)}`);
assert.ok(local.slice(1).every(part => part.length >= 30 || /^It is fixed/.test(part)), "local: a clause cut off too short");

console.log("ok");
