// node modules/common/models/mediaPlayback.test.js
const assert = require("assert");
const P = require("./mediaPlayback.js");

// Progress is a fraction of the track, clamped: a slider or ring fed 1.2 draws past its end.
assert.strictEqual(P.progress(30, 120), 0.25);
assert.strictEqual(P.progress(120, 120), 1);
assert.strictEqual(P.progress(130, 120), 1, "a position past the end clamps");
assert.strictEqual(P.progress(-2, 120), 0, "a negative position clamps");
// No length is a stream, or no player at all: nothing to be a fraction of.
assert.strictEqual(P.progress(30, 0), 0);
assert.strictEqual(P.progress(0, 0), 0);
assert.strictEqual(P.progress(NaN, 120), 0, "a player that reports no position");
assert.strictEqual(P.progress(30, NaN), 0, "a player that reports no length");

// The readout never runs past the length beside it.
assert.strictEqual(P.elapsed(30, 120), 30);
assert.strictEqual(P.elapsed(130, 120), 120);
assert.strictEqual(P.elapsed(0, 0), 0);

// Cycling players wraps, and starts from the first when the current one is gone.
const a = { name: "a" }, b = { name: "b" }, c = { name: "c" };
assert.strictEqual(P.following([a, b, c], a), b);
assert.strictEqual(P.following([a, b, c], c), a, "wraps to the first");
assert.strictEqual(P.following([a, b, c], null), a, "no current player");
assert.strictEqual(P.following([a, b], { name: "gone" }), a, "current player left the bus");
assert.strictEqual(P.following([], a), null, "no players at all");
assert.strictEqual(P.following(undefined, a), null);

console.log("ok: media progress, elapsed time and player cycling");
