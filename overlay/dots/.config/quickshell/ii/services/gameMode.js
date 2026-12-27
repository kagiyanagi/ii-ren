// GameMode's plain logic, with no shell in it: `node services/gameMode.test.js`.

// What each "turn off while playing" chip writes; the keys p3's game mode wrote in one lump.
var EFFECTS = {
    animations: { "animations:enabled": 0 },
    blur: { "decoration:blur:enabled": 0 },
    shadows: { "decoration:shadow:enabled": 0 },
    gaps: { "general:gaps_in": 0, "general:gaps_out": 0, "general:border_size": 1 },
    // Irrelevant with rounding 0, but 0 is out of range (min 1, 2 before 0.57)
    rounding: { "decoration:rounding": 0, "decoration:rounding_power": 2 },
    transparency: {}
};

var RULE_MARKER = "shell:game-mode-";
var OPAQUE = 'opacity="1.0 override 1.0 override 1.0 override",opaque=true';

function rule(name, match, effect) {
    return 'hl.window_rule({name="' + RULE_MARKER + name + '",match={' + match + '},' + effect + '})';
}

// Hyprland's options and window rules for these settings; `null` settings mean off.
function hyprland(settings) {
    var options = {};
    var rules = [];
    if (!settings)
        return { options: options, rules: rules };
    Object.keys(EFFECTS).forEach(function (name) {
        if (settings.effectsOff.indexOf(name) !== -1)
            Object.assign(options, EFFECTS[name]);
    });
    if (settings.effectsOff.indexOf("transparency") !== -1)
        rules.push(rule("opaque", 'class=".*"', OPAQUE));
    if (settings.clearScreen) {
        // 1: any fullscreen window, not only those a rule marks as a game. The screen keeps each
        // buffer until its next refresh, so the game waits for it, V-Sync or not: 60 fps at 60 Hz.
        // An explicit 0, as the user's own config may ask for it.
        options["render:direct_scanout"] = settings.directScanout ? 1 : 0;
        // Nothing covers the game now, so any rule asking for tearing gets it, and Intel's
        // driver refuses every such frame: the picture freezes.
        options["general:allow_tearing"] = 0;
        // Nothing behind an opaque window is drawn, and only such a one goes to the screen directly.
        rules.push(rule("fullscreen", 'fullscreen=true', OPAQUE));
    }
    if (settings.keepAwake)
        rules.push(rule("awake", 'class=".*"', 'idle_inhibit="fullscreen"'));
    return { options: options, rules: rules };
}

// One write that turns `before` into `after`, or null: every write reloads Hyprland.
function change(before, after) {
    var set = {};
    var any = false;
    Object.keys(after.options).forEach(function (key) {
        if (before.options[key] !== after.options[key]) {
            set[key] = after.options[key];
            any = true;
        }
    });
    Object.keys(before.options).forEach(function (key) {
        if (after.options[key] === undefined) {
            set[key] = "[[EMPTY]]"; // the configurator's word for taking a key out
            any = true;
        }
    });
    var rulesDiffer = before.rules.join("\n") !== after.rules.join("\n");
    if (!any && !rulesDiffer)
        return null;
    return {
        set: set,
        extras: rulesDiffer ? { removeMatching: [RULE_MARKER], addLines: after.rules } : null
    };
}

// The frame limit in a MangoHud.conf, "" without one. MangoHud takes the last.
function frameLimit(text) {
    var found = String(text).match(/^[ \t]*fps_limit[ \t]*=[ \t]*([0-9,.+]+)/gm);
    return found ? found[found.length - 1].split("=")[1].trim() : "";
}

// The same file with this limit, or with none for "". Everything else stays as it is.
function withFrameLimit(text, limit) {
    var kept = String(text).split("\n").filter(function (line) {
        return !/^[ \t]*fps_limit[ \t]*=/.test(line);
    }).join("\n");
    if (!limit)
        return kept;
    return kept + (kept.length && !kept.endsWith("\n") ? "\n" : "") + "fps_limit=" + limit + "\n";
}

if (typeof module !== "undefined")
    module.exports = { hyprland: hyprland, change: change, frameLimit: frameLimit, withFrameLimit: withFrameLimit };
