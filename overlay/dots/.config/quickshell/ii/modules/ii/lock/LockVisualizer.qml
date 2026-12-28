pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.modules.common
import qs.services

/**
 * The music as bars along the bottom of the lock. It runs its own cava, so that nothing
 * listens once the lock is gone and the bars' number, speed and smoothness are the user's.
 */
Item {
    id: root

    // A preview has no music to show: it stands still in a wave of its own.
    property bool preview: false

    readonly property var conf: Config.options.lock.visualizer
    readonly property int thickness: root.conf.thickness
    // 120 bars at the most, each a rectangle moved with every sample; thin ones stand
    // further apart, so that they still reach from edge to edge.
    readonly property int count: Math.max(4, Math.min(120, Math.floor((root.width + root.conf.gap) / Math.max(1, root.thickness + root.conf.gap))))
    readonly property real step: Math.max(root.thickness + root.conf.gap, root.count < 120 ? 0 : root.width / root.count)
    readonly property bool mirrored: root.conf.shape === "mirror"
    readonly property int bands: root.mirrored ? Math.ceil(root.count / 2) : root.count
    readonly property bool wanted: root.visible && !root.preview && (MprisController.activePlayer?.isPlaying ?? false)

    property var points: []
    // Where the lava's colours stand, moved on with each sample rather than by an animation.
    property real phase: 0

    readonly property color colStart: LockTheme.resolve(root.conf.color, Appearance.m3colors.m3primaryFixed)
    readonly property color colEnd: LockTheme.resolve(root.conf.colorEnd, Appearance.m3colors.m3tertiaryFixedDim)
    function mix(t: real): color {
        return Qt.rgba(root.colStart.r + (root.colEnd.r - root.colStart.r) * t, root.colStart.g + (root.colEnd.g - root.colStart.g) * t,
            root.colStart.b + (root.colEnd.b - root.colStart.b) * t, 1);
    }
    function barColor(index: int): color {
        const at = index / Math.max(1, root.count - 1);
        switch (root.conf.colorMode) {
        case "gradient": return root.mix(at);
        case "lava": return root.mix(0.5 + 0.5 * Math.sin((at + root.phase) * 2 * Math.PI));
        case "spectrum": return Qt.hsla(at * 0.85, 0.75, 0.68, 1);
        }
        return root.colStart;
    }
    function barLevel(index: int): real {
        let band = index;
        if (root.mirrored)
            band = Math.min(root.bands - 1, Math.floor(Math.abs(index - (root.count - 1) / 2)));
        if (root.preview)
            return 0.35 + 0.25 * Math.sin(band * 0.55) + 0.15 * Math.sin(band * 1.7);
        return Math.max(0, Math.min(1, (root.points[band] ?? 0) / 1000 * root.conf.sensitivity / 100));
    }

    opacity: root.preview || root.points.length > 0 ? root.conf.opacity : 0
    Behavior on opacity {
        animation: Appearance.animation.elementMoveSlow.numberAnimation.createObject(this)
    }

    readonly property string cavaConfig: `[general]\nframerate = ${root.conf.framerate}\nautosens = 1\nbars = ${root.bands}\n`
        + `[output]\nmethod = raw\nraw_target = /dev/stdout\ndata_format = ascii\nascii_max_range = 1000\nchannels = mono\nmono_option = average\n`
        + `[smoothing]\nnoise_reduction = ${Math.max(0, Math.min(100, root.conf.smoothness))}\n`
    onCavaConfigChanged: if (cava.running) cava.running = false

    Process {
        id: cava
        command: ["cava", "-p", "/dev/stdin"]
        stdinEnabled: true
        onStarted: {
            cava.write(root.cavaConfig);
            cava.stdinEnabled = false;
        }
        onExited: {
            root.points = [];
            cava.stdinEnabled = true;
        }
        stdout: SplitParser {
            onRead: data => {
                root.points = data.split(";").slice(0, root.bands).map(Number);
                if (root.conf.colorMode === "lava")
                    root.phase = (Date.now() / 1000 / Math.max(1, root.conf.lavaSpeed)) % 1;
            }
        }
    }
    // Slowly, so that a cava that will not start is not asked again and again.
    Timer {
        interval: 400
        repeat: false
        running: root.wanted && !cava.running && cava.stdinEnabled
        onTriggered: cava.running = true
    }
    onWantedChanged: if (!root.wanted) cava.running = false

    Repeater {
        model: root.visible ? root.count : 0
        Rectangle {
            id: bar
            required property int index
            readonly property real level: root.barLevel(bar.index) * root.height
            readonly property bool dot: root.conf.shape === "dots"
            x: (root.width - (root.count - 1) * root.step - root.thickness) / 2 + bar.index * root.step
            y: root.height - (bar.dot ? Math.max(root.thickness, bar.level) : height)
            width: root.thickness
            height: bar.dot ? root.thickness : Math.max(root.thickness, bar.level)
            radius: width / 2
            color: root.barColor(bar.index)
        }
    }
}
