// node services/agent/toolCalls.test.js
const assert = require("assert");
const { formatArgs, resultText } = require("./toolCalls.js");

// A lone command is the line itself, not a JSON string of it.
assert.strictEqual(formatArgs({ command: "ls -la 'a b'" }), "ls -la 'a b'");
assert.strictEqual(formatArgs({ code: "print(1)" }), "print(1)");
assert.strictEqual(formatArgs({ query: 42 }), "42");
// Anything else is the whole set, in the order the agent sent it.
assert.strictEqual(formatArgs({ path: "/x", line: 3 }), '{\n  "path": "/x",\n  "line": 3\n}');
assert.strictEqual(formatArgs({ command: "ls", cwd: "/" }), '{\n  "command": "ls",\n  "cwd": "/"\n}');
for (const none of [null, undefined, "", "ls", 3, {}])
    assert.strictEqual(formatArgs(none), "", `no arguments: ${JSON.stringify(none)}`);
// A cycle cannot be printed; it shows nothing rather than throwing.
const loop = { a: 1, b: 2 };
loop.self = loop;
assert.strictEqual(formatArgs(loop), "");

// Every shape a tool answers in has text, so the return box is never empty.
assert.strictEqual(resultText({ output: "done\n", exit_code: 1 }), "done\n");
assert.strictEqual(resultText({ error: "denied", output: "partial" }), "denied");
assert.strictEqual(resultText({ error: null, output: "fine" }), "fine");
assert.strictEqual(resultText({ content: "line 1\nline 2", total_lines: 2 }), "line 1\nline 2");
assert.strictEqual(resultText("plain"), "plain");
assert.strictEqual(resultText(7), "7");
assert.strictEqual(resultText(false), "false");
assert.strictEqual(resultText({ hits: [1] }), '{\n  "hits": [\n    1\n  ]\n}');
assert.strictEqual(resultText(null), "");
assert.strictEqual(resultText(undefined), "");

console.log("ok");
