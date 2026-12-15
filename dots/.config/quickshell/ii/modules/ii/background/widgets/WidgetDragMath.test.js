// node modules/ii/background/widgets/WidgetDragMath.test.js
const assert = require("node:assert/strict");
const M = require("./WidgetDragMath.js");

// Grid: the last line is a whole number of steps from the minimum, and a cell
// only commits once the pointer has travelled a full step from the last commit.
assert.equal(M.gridMaximum(0, 95, 10), 90);
assert.equal(M.gridMaximum(-5, 100, 10), 95);
assert.equal(M.snapToGrid(23, 10, 0, 90), 20);
assert.equal(M.snapToGrid(97, 10, 0, 90), 90, "clamped to the last grid line");
assert.equal(M.snapToGrid(-7, 10, -5, 90), -5, "clamped to the minimum");
assert.deepEqual(M.advanceGrid(106, 100, 100, 10, 0, 500), {anchor: 100, value: 100}, "jitter stays put");
assert.deepEqual(M.advanceGrid(94, 100, 100, 10, 0, 500), {anchor: 100, value: 100}, "jitter stays put backwards");
assert.deepEqual(M.advanceGrid(110, 100, 100, 10, 0, 500), {anchor: 110, value: 110});
assert.deepEqual(M.advanceGrid(135, 100, 100, 10, 0, 500), {anchor: 130, value: 130}, "several cells at once");
assert.deepEqual(M.advanceGrid(75, 100, 100, 10, 0, 500), {anchor: 80, value: 80});
assert.deepEqual(M.advanceGrid(530, 490, 490, 10, 0, 500), {anchor: 530, value: 500}, "value clamps, anchor follows the pointer");

// Snap is a Schmitt trigger: acquired inside enter, held until past exit.
assert.equal(M.shouldHoldSnap(130, 100, 32), true);
assert.equal(M.shouldHoldSnap(133, 100, 32), false);

assert.deepEqual(M.resolveOtherSize({width: 80, height: 40, scale: 1.5}, 2, 1, 10, 20), {width: 80, height: 40, scale: 1.5});
assert.deepEqual(M.resolveOtherSize({width: 0, height: 40, scale: 0}, 2, 0.5, 10, 20), {width: 10, height: 40, scale: 1},
    "an unmeasured axis falls back to the dragged widget's own; no registered scale reads the model's");
assert.deepEqual(M.resolveOtherSize(undefined, 2, 0.5, 10, 20), {width: 10, height: 20, scale: 1});
assert.deepEqual(M.resolveOtherSize(undefined, undefined, 0.5, 10, 20), {width: 10, height: 20, scale: 1});
assert.deepEqual(M.resolveOtherSize(null, 0, 1, 10, 20), {width: 10, height: 20, scale: 1});

// One unscaled 100x50 neighbour at (300, 200); the dragged widget is 60x40 at scale 1.
const own = {width: 60, height: 40, left: 0, right: 60, top: 0, bottom: 40};
const other = {x: 300, y: 200, width: 100, height: 50, scale: 1};
const xs = M.snapCandidates(true, 250, 210, own, [other], 1000, 600);
assert.deepEqual(xs.map(c => [c.target, c.guide]), [
    [300, 300],  // left to left
    [340, 400],  // right to right
    [400, 400],  // left to its right
    [240, 300],  // right to its left
    [470, 500],  // screen centre
]);
assert.deepEqual(xs.map(c => c.distance), [50, 90, 150, 10, 220]);
assert.equal(M.snapCandidates(true, 250, 900, own, [other], 1000, 600).length, 1, "too far across: only the centre line");
const ys = M.snapCandidates(false, 150, 300, own, [other], 800, 600);
assert.deepEqual(ys.map(c => [c.target, c.guide]), [[200, 200], [210, 250], [250, 250], [160, 200], [380, 400]]);
// Visual edges: a neighbour drawn at half scale and a dragged widget drawn at 1.5.
const scaledOwn = {width: 60, height: 40, left: -15, right: 75, top: -10, bottom: 50};
const scaled = M.snapCandidates(true, 0, 200, scaledOwn, [{...other, scale: 0.5}], 1000, 600);
assert.deepEqual(scaled.slice(0, 4).map(c => [c.target, c.guide]), [[340, 325], [300, 375], [390, 375], [250, 325]]);

const pick = (candidates, min, max) => M.nearestValidCandidate(candidates, min, max, 18);
assert.equal(pick(xs, 0, 1000).target, 240, "nearest within the enter threshold");
assert.equal(pick(xs, 245, 1000), null, "out of bounds and too far are both refused");
assert.equal(pick([{target: 5, distance: 3}, {target: 9, distance: 3}], 0, 100).target, 5, "a tie keeps the first");
assert.equal(pick([{target: NaN, distance: 0}, null, {target: 1, distance: Infinity}], 0, 100), null);

// Resize: 5% steps, a detent at 100%, Shift for 1%, and the bounds always win.
const q = (raw, free = false, min = 0.5, max = 2) => M.quantiseScale(raw, min, max, free, 0.05, 0.03);
assert.equal(q(1.02), 1);
assert.equal(q(0.975), 1);
assert.equal(q(1.04), 1.05);
assert.equal(q(1.37), 1.35);
assert.equal(q(1.024, true), 1.02, "Shift skips the detent");
assert.equal(q(3), 2);
assert.equal(q(0.1), 0.5);
assert.equal(q(1.9, false, 0.5, 1.83), 1.83, "a fit limit off the 5% grid still holds");
assert.equal(M.pinnedOrigin(100, 200, 0.5), 150);
assert.equal(M.pinnedOrigin(100, 200, -0.25), 75);
assert.equal(M.maxScaleOnScreen(1920, 1080, 400, 300, 1, 0.5, 2), 2);
assert.equal(M.maxScaleOnScreen(1920, 1080, 800, 900, 1, 0.5, 2), 1.2);
assert.equal(M.maxScaleOnScreen(1920, 1080, 4000, 4000, 1, 0.5, 2), 0.5);
assert.equal(M.maxScaleOnScreen(1920, 1080, 0, 0, 1, 0.5, 2), 2, "unmeasured size does not divide by zero");

// Lock-screen centring: a row of two, either axis, gaps and scaled members.
assert.equal(M.drawnLength({width: 200, scale: 0.5}, "width", 7), 100);
assert.equal(M.drawnLength({width: 0, scale: 0.5}, "width", 7), 7);
assert.equal(M.drawnLength(undefined, "height", 7), 7);
assert.equal(M.centeredGroupOffset([100, 60], 0, 20, 100), -40);
assert.equal(M.centeredGroupOffset([100, 60], 1, 20, 60), 60);
assert.equal(M.centeredGroupOffset([100], 0, 20, 100), 0);
const members = [{instanceId: "a"}, {id: "b"}];
const sizes = {a: {width: 100, height: 60, scale: 1}, b: {width: 200, height: 80, scale: 0.5}};
for (const spacing of [0, 20, 40]) {
    for (const alignment of ["horizontal", "", undefined]) {
        assert.equal(M.centeredOffset(true, alignment, members, sizes, 0, spacing, 100), -(100 + spacing) / 2);
        assert.equal(M.centeredOffset(true, alignment, members, sizes, 1, spacing, 100), (100 + spacing) / 2);
        assert.equal(M.centeredOffset(false, alignment, members, sizes, 0, spacing, 60), 0);
    }
    assert.equal(M.centeredOffset(true, "vertical", members, sizes, 0, spacing, 100), 0);
    assert.equal(M.centeredOffset(false, "vertical", members, sizes, 0, spacing, 60), -(40 + spacing) / 2);
    assert.equal(M.centeredOffset(false, "vertical", members, sizes, 1, spacing, 40), (60 + spacing) / 2);
    for (const horizontal of [true, false]) {
        assert.equal(M.centeredOffset(horizontal, "grid", members, sizes, 0, spacing, 50), 0, "unknown alignment");
        assert.equal(M.centeredOffset(horizontal, "vertical", members.slice(0, 1), sizes, 0, spacing, 50), 0, "single member");
        assert.equal(M.centeredOffset(horizontal, "horizontal", [], sizes, 0, spacing, 50), 0, "empty group");
    }
}
assert.equal(M.centeredOffset(true, "horizontal", members, {}, 1, 20, 90), 55, "unmeasured members take the widget's own length");

console.log("ok: widget grid, snap, resize and centring maths");
