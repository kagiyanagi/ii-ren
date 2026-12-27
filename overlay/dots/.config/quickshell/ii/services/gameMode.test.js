// node services/gameMode.test.js
const assert = require("assert");
const { hyprland, change, frameLimit, withFrameLimit } = require("./gameMode.js");

const all = { effectsOff: ["animations", "blur", "shadows", "gaps", "rounding", "transparency"],
    clearScreen: true, directScanout: true, keepAwake: true };
const off = hyprland(null);
const on = hyprland(all);
assert.strictEqual(on.options["render:direct_scanout"], 1);
assert.strictEqual(on.options["animations:enabled"], 0);
assert.strictEqual(on.options["general:allow_tearing"], 0, "a torn frame is refused and freezes the game");
const composed = hyprland({ ...all, directScanout: false });
assert.strictEqual(composed.options["render:direct_scanout"], 0, "written, or the user's own value would cap the game");
assert.strictEqual(composed.options["general:allow_tearing"], 0);
assert.deepStrictEqual(change(on, composed), { set: { "render:direct_scanout": 0 }, extras: null });
assert.ok(!("render:direct_scanout" in hyprland({ ...all, clearScreen: false }).options));
assert.ok(!on.rules.some(r => r.includes("immediate")));
assert.strictEqual(on.rules.length, 3);
assert.ok(on.rules.every(r => r.includes('name="shell:game-mode-')), "off finds every rule by the marker");

// Off takes out exactly what on put in, in one write.
const back = change(on, off);
assert.deepStrictEqual(Object.keys(back.set).sort(), Object.keys(on.options).sort());
assert.ok(Object.values(back.set).every(v => v === "[[EMPTY]]"));
assert.deepStrictEqual(back.extras, { removeMatching: ["shell:game-mode-"], addLines: [] });
assert.strictEqual(change(on, hyprland(all)), null, "nothing new is no write: each one reloads Hyprland");

// One chip changes its own keys and leaves the rules alone.
const gaps = change(on, hyprland({ ...all, effectsOff: all.effectsOff.filter(e => e !== "gaps") }));
assert.deepStrictEqual(Object.keys(gaps.set).sort(), ["general:border_size", "general:gaps_in", "general:gaps_out"]);
assert.strictEqual(gaps.extras, null);

// MangoHud.conf: the limit comes and goes, the rest of the file stays.
const conf = "# mine\nalpha=0\n";
assert.strictEqual(frameLimit(conf), "");
assert.strictEqual(frameLimit(withFrameLimit(conf, 60)), "60");
assert.strictEqual(withFrameLimit(withFrameLimit(conf, 60), ""), conf);
assert.strictEqual(withFrameLimit("fps_limit=144\nalpha=0", 60), "alpha=0\nfps_limit=60\n");
assert.strictEqual(frameLimit("fps_limit = 144,60\nfps_limit_method=late"), "144,60");
assert.strictEqual(withFrameLimit("", 90), "fps_limit=90\n");
console.log("gameMode.js ok");
