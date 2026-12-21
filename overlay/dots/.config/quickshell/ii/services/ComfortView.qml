pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.common

/**
 * Comfort View, Android's eye comfort in one switch: less colour, warmer, the brightest
 * whites capped. It is a stage of DisplayColorFilter's generated shader, so it stacks on
 * each display's calibration and on Night Light (gamma, not a shader), and pauses as the
 * calibration does while ScreenShader puts a filter of its own in the one shader slot.
 */
Singleton {
    id: root

    readonly property bool manualEnable: Config.options?.light?.comfortView?.enable ?? false
    readonly property bool automatic: Config.options?.light?.comfortView?.automatic ?? false
    readonly property int intensity: Config.options?.light?.comfortView?.intensity ?? 50

    // Turned off inside Night Light's hours: stays off until the schedule next turns.
    property bool heldOff: false
    readonly property bool scheduled: root.automatic && Hyprsunset.shouldBeOn && !root.heldOff
    readonly property bool active: Config.ready && (root.manualEnable || root.scheduled)
    readonly property bool paused: root.active && ScreenShader.active

    readonly property string statusText: root.paused ? Translation.tr("Paused while %1 is on").arg(ScreenShader.statusText)
        : root.active ? (root.manualEnable ? Translation.tr("On") : Translation.tr("On until %1").arg(Hyprsunset.to))
        : root.automatic ? Translation.tr("Turns on at %1").arg(Hyprsunset.from)
        : Translation.tr("Off")

    Connections {
        target: Hyprsunset
        function onShouldBeOnChanged() {
            root.heldOff = false;
        }
    }

    function toggle(on) {
        if (on === undefined)
            on = !root.active;
        root.heldOff = !on && root.automatic && Hyprsunset.shouldBeOn;
        Config.options.light.comfortView.enable = on;
    }

    function setAutomatic(on) {
        root.heldOff = false;
        Config.options.light.comfortView.automatic = on;
    }

    function setIntensity(value) {
        Config.options.light.comfortView.intensity = Math.max(0, Math.min(100, Math.round(value)));
    }

    // GLSL on DisplayColorFilter's `calibrated`, "" while off. Legacy ii-ren's tuning:
    // at 100, 85% less chroma, a warm gain of (1.10, 1.025, 0.625), whites held to 0.85.
    readonly property string shaderStage: {
        if (!root.active)
            return "";
        const i = root.intensity / 100;
        const warmth = i * 0.5;
        const n = value => Number(value).toFixed(4);
        return "    {\n"
            + "        float comfortLuma = dot(calibrated, vec3(0.2126, 0.7152, 0.0722));\n"
            + `        calibrated = mix(vec3(comfortLuma), calibrated, ${n(1 - i * 0.85)});\n`
            + `        calibrated = min(calibrated * vec3(${n(1 + warmth * 0.20)}, ${n(1 + warmth * 0.05)}, ${n(1 - warmth * 0.75)}), vec3(${n(1 - i * 0.15)}));\n`
            + "    }";
    }
}
