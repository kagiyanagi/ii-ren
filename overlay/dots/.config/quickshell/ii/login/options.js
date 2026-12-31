.pragma library

// The shell settings the login screen's own files read, with what they are while the shell
// has not written any. services/LoginScreen.qml sends the same keys, so one list says it all;
// tools/check-login.py compares it with what the theme's files ask for.
var DEFAULTS = {
    appearance: {
        extraBackgroundTint: true,
        roundingValue: 28,
        sharpMode: false,
        colorfulScrollbar: false,
        settingsPerformanceMode: true,
        gapsOut: 5,
        animationMultiplier: 0.8,
        transparency: { enable: false, popups: false, backgroundTransparency: 0.48, contentTransparency: 0.38 },
        fonts: {
            main: "Google Sans Flex",
            numbers: "Google Sans Flex",
            title: "Google Sans Flex",
            iconNerd: "Maple Mono NF",
            monospace: "Maple Mono NF",
            reading: "Readex Pro",
            expressive: "Space Grotesk",
            roundnessFull: true
        }
    },
    background: { widgets: { gridStep: 10 } },
    bar: { verbose: true, sizes: { height: 40, width: 44 } },
    battery: { low: 20, critical: 5 },
    dock: { height: 60 },
    interactions: { scrolling: { fasterTouchpadScroll: false, touchpadKinetic: true, mouseScrollDeltaThreshold: 120, mouseScrollFactor: 120, touchpadScrollFactor: 450 } },
    oledSaver: { enable: false, antiBurnIn: false, cursorHideDelay: 5, lockTimeout: 10, clockStyle: "widgets", wallpaperLens: true },
    search: { appearance: { accentPanels: true, accentStrength: 0.12 } },
    time: { format: "hh:mm", dateFormat: "MM/dd, ddd", firstDayOfWeek: 6 },
    userProfile: { imageStyle: "initial", avatarShape: "Cookie9Sided", avatarColor: "primary", customName: "", imagePath: "" }
};

function isBranch(value) {
    return value !== null && typeof value === "object" && typeof value.length !== "number";
}

// `given` over the defaults, and nothing of it the defaults do not have.
function over(given, defaults) {
    defaults = defaults || DEFAULTS;
    var result = {};
    for (var key in defaults) {
        var value = given ? given[key] : undefined;
        if (isBranch(defaults[key]))
            result[key] = over(value, defaults[key]);
        else
            result[key] = typeof value !== typeof defaults[key] || value === null ? defaults[key]
                : typeof value === "object" ? Array.from(value) : value;
    }
    return result;
}

// A settings object of QML's as a plain one.
function plain(object) {
    var result = {};
    for (var key in object) {
        var value = object[key];
        if (key === "objectName" || typeof value === "function")
            continue;
        result[key] = isBranch(value) ? plain(value) : typeof value === "object" && value !== null ? Array.from(value) : value;
    }
    return result;
}

// An object of settings written into the one that holds the defaults, key by known key: a
// look from another version leaves what it does not know as it is.
function apply(target, given) {
    for (var key in given) {
        if (key === "objectName" || target[key] === undefined || typeof target[key] === "function")
            continue;
        if (isBranch(target[key]) && isBranch(given[key]))
            apply(target[key], given[key]);
        else if (!isBranch(target[key]) && given[key] !== null) {
            try {
                target[key] = given[key];
            } catch (error) {
                console.warn("[login] " + key + " keeps its default: " + error);
            }
        }
    }
}
