// node services/speechMatch.test.js
const assert = require("assert");
const { findPhrase, findWordAt, findWordAtOffset } = require("./speechMatch.js");

const rendered = "Files are read first.\nThen the patch is written and checked.";

// Plain sentence, and the positions really do bracket it.
const plain = findPhrase(rendered, "Then the patch is written and checked.");
assert.strictEqual(rendered.slice(plain.start, plain.end), "Then the patch is written and checked.");

// The source still carries markdown the view has already dropped.
const bold = findPhrase(rendered, "Files are **read** first.");
assert.strictEqual(rendered.slice(bold.start, bold.end), "Files are read first.");

// Wrapped source, one line on screen.
const wrapped = findPhrase(rendered, "Then the patch\n  is written and checked.");
assert.strictEqual(rendered.slice(wrapped.start, wrapped.end), "Then the patch is written and checked.");

// A URL the renderer ate: head and tail anchor what is left.
const linked = findPhrase("See the handbook for the rest of it, then stop.",
    "See the [handbook](https://example.com/a/very/long/path) for the rest of it, then stop.");
assert.strictEqual(linked.start, 0);
assert.strictEqual(linked.end, "See the handbook for the rest of it, then stop.".length);

// Nothing of the phrase here: no highlight rather than a wrong one.
assert.strictEqual(findPhrase(rendered, "An entirely different sentence."), null);
assert.strictEqual(findPhrase(rendered, "   "), null);

// Word by word, shared out by characters: start, middle and end of the passage.
const line = "Greetings, Master. All functions are synchronized.";
const word = (p) => { const w = findWordAt(line, line, p); return line.slice(w.start, w.end); };
assert.strictEqual(word(0), "Greetings,");
assert.strictEqual(word(0.999), "synchronized.");
assert.strictEqual(word(14 / line.length), "Master.");
// Markdown in the source still lands on the rendered word.
const marked = findWordAt("All functions are synchronized.", "All **functions** are synchronized.", 0.2);
assert.strictEqual("All functions are synchronized.".slice(marked.start, marked.end), "functions");
assert.strictEqual(findWordAt(line, "nothing like this at all", 0.5), null);

// A provider's own word offsets, counted against the source markdown.
const source = "Greetings, **Master**. All cognitive functions are fully synchronized.";
const shown = "Greetings, Master. All cognitive functions are fully synchronized.";
const spokenWord = (offset) => { const w = findWordAtOffset(shown, source, offset); return shown.slice(w.start, w.end); };
assert.strictEqual(spokenWord(0), "Greetings,");
assert.strictEqual(spokenWord(source.indexOf("Master")), "Master.");      // past the **
assert.strictEqual(spokenWord(source.indexOf("cognitive")), "cognitive");
assert.strictEqual(spokenWord(source.indexOf("synchronized")), "synchronized.");
// An offset inside a word still marks that word, not its neighbour.
assert.strictEqual(spokenWord(source.indexOf("functions") + 3), "functions");

// Qt renders a list bullet, a number, a task box and a quote bar as layout, not
// text (measured off TextEdit.getText). Counted as text, each one pushed the mark
// a marker further ahead: "run" marked "every", "After" marked "that".
const listSource = "Here is the plan:\n- read the files first\n- [ ] then write the patch\n1. run every check\n\n> After that we test it.";
const listShown = "Here is the plan: read the files first then write the patch run every check After that we test it.";
for (const w of ["plan", "read", "write", "patch", "run", "check", "After", "test"]) {
    const hit = findWordAtOffset(listShown, listSource, listSource.indexOf(w));
    assert.strictEqual(listShown.slice(hit.start, hit.end).replace(/[:.]$/, ""), w, `list: ${w}`);
}
// A table's cells arrive separated by U+FDD0/U+FDD1, and its delimiter row is gone.
const table = findWordAtOffset("see \ufdd0a\ufdd0b\ufdd0c\ufdd0d\ufdd1 done", "see\n\n| a | b |\n|---|---|\n| c | d |\n\ndone", 34);
assert.strictEqual("see \ufdd0a\ufdd0b\ufdd0c\ufdd0d\ufdd1 done".slice(table.start, table.end), "done");

// A passage split by a code block covers two views. Each marks only its own part:
// the first used to pin the mark on its last word for the rest of the passage.
const views = ["Run the build like this:", "That prints the version. Then restart."];
const across = "Run the build like this:\n\n```sh\nmake all\n```\n\nThat prints the version.";
const marksIn = (w) => views.map(v => { const hit = findWordAtOffset(v, across, across.indexOf(w)); return hit ? v.slice(hit.start, hit.end) : null; });
assert.deepStrictEqual(marksIn("Run"), ["Run", null]);
assert.deepStrictEqual(marksIn("make"), [null, null]);
assert.deepStrictEqual(marksIn("That"), [null, "That"]);
assert.deepStrictEqual(marksIn("version"), [null, "version."]);
// Pieces shorter than an anchor at the view's edges.
const short = "see below.\n\n```\nx\n```\n\nok then";
assert.strictEqual(findWordAtOffset("It ends here: see below.", short, 4).start, "It ends here: ".length + 4);
assert.strictEqual(findWordAtOffset("ok then go.", short, short.indexOf("then")).start, 3);
assert.strictEqual(findWordAtOffset("It ends here: see below.", short, short.indexOf("then")), null);
// The estimate follows the same placement.
assert.strictEqual(findWordAt(views[0], across, 0.999), null);
assert.notStrictEqual(findWordAt(views[1], across, 0.999), null);

// The formula pattern the transcript renders with, as read-aloud uses it.
const SpeechMatch = require("./speechMatch.js");
const formulas = s => (s.match(SpeechMatch.formulaPattern()) ?? []).filter(SpeechMatch.isFormula);
assert.deepStrictEqual(formulas("so $x^2$ and $$y$$ and \\(z\\) and \\[w\\]"), ["$x^2$", "$$y$$", "\\(z\\)", "\\[w\\]"]);
assert.deepStrictEqual(formulas("it costs $5 and $10, or \\$3 and \\$4"), [], "prose dollars are not a formula");
assert.deepStrictEqual(formulas("set `$HOME` and `$PATH`"), [], "inline code is not a formula");
assert.deepStrictEqual(formulas("costs $10, see `$HOME`"), [], "a dollar before inline code opened a formula");

// A formula and an image are one object on screen; every word said for one
// marks it. Hand-written from TextEdit.getText of the rendered markdown.
const mathSource = "The energy is $E = mc^2$, so ![x](a.png) and **more** &amp; <b>bold</b> here.";
const mathShown = "The energy is  ￼, so ￼ and more & bold here.";
const at = (offset) => { const w = findWordAtOffset(mathShown, mathSource, offset); return w && mathShown.slice(w.start, w.end); };
assert.strictEqual(at(mathSource.indexOf("$E")), "￼,");
assert.strictEqual(at(mathSource.indexOf("more")), "more");
assert.strictEqual(at(mathSource.indexOf("&amp;")), "&");
assert.strictEqual(at(mathSource.indexOf("bold")), "bold");
assert.strictEqual(at(mathSource.indexOf("here")), "here.");
assert.deepStrictEqual(findPhrase(mathShown, mathSource), { start: 0, end: mathShown.length });

console.log("ok");
