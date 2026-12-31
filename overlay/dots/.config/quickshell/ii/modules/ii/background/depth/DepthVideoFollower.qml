import QtQuick
import QtMultimedia

/**
 * A second video played in step with the wallpaper's own, in another window: its cut-out, or
 * the video again. The two players share a clock but not a start, so they never drift; what
 * is left is to find how far apart they are. Each tells its position every 50 ms, a whole
 * frame at a time, and the mean of a second of those is exact to a few ms: far off it seeks,
 * a little off it runs a touch faster or slower until it is not.
 */
Item {
    id: root

    property string source: ""
    // The player to follow; without one, the picture stands at `position`.
    property var leader: null
    property real position: 0
    // Nobody looks: stand still.
    property bool following: true

    readonly property bool leading: root.leader !== null && root.leader.playing && root.following
    property bool inStep: false
    readonly property bool ready: root.inStep && player.hasVideo

    // How far apart is far, a step's samples, and what is close enough, in ms.
    readonly property real farApart: 120
    readonly property real closeEnough: 8
    readonly property int samples: 16

    property real leaderAt: 0
    property real leaderWhen: 0
    property real sum: 0
    property int count: 0
    property real quietUntil: 0

    onLeadingChanged: root.start()
    onLeaderChanged: root.start()
    onPositionChanged: root.start()
    onSourceChanged: root.start()

    function restart(quiet) {
        root.sum = 0;
        root.count = 0;
        root.quietUntil = Date.now() + quiet;
    }
    function start() {
        root.leaderWhen = 0;
        player.playbackRate = 1;
        root.restart(0);
        if (root.leading) {
            player.play();
            return;
        }
        player.pause();
        stand.restart();
    }
    // Where it was stopped is told a tick late.
    Timer {
        id: stand
        interval: 60
        onTriggered: {
            if (root.leading || player.duration <= 0)
                return;
            const at = (root.leader ? root.leader.position : root.position) % player.duration;
            if (!root.inStep || player.position !== at)
                player.position = at;
            root.inStep = true;
        }
    }

    Connections {
        target: root.leader
        ignoreUnknownSignals: true
        function onPositionChanged() {
            root.leaderAt = root.leader.position;
            root.leaderWhen = Date.now();
            // Moved while standing (a seek).
            if (!root.leading)
                stand.restart();
        }
    }

    function compare() {
        const now = Date.now();
        const length = player.duration;
        if (!root.leading || root.leaderWhen === 0 || length <= 0 || now < root.quietUntil)
            return;
        const wanted = root.leaderAt + (now - root.leaderWhen);
        let off = (player.position - wanted) % length;
        off += off > length / 2 ? -length : off < -length / 2 ? length : 0;
        if (Math.abs(off) > root.farApart) {
            // Twice in a row: the end of a loop reads as far off for one tick.
            if (++root.strays < 2)
                return;
            root.strays = 0;
            player.position = (wanted + 60) % length;
            root.restart(350);
            return;
        }
        root.strays = 0;
        root.inStep = true;
        root.sum += off;
        if (++root.count < root.samples)
            return;
        const mean = root.sum / root.count;
        player.playbackRate = Math.abs(mean) <= root.closeEnough ? 1 : Math.max(0.9, Math.min(1.1, 1 - mean / 1000));
        root.restart(player.playbackRate === 1 ? 0 : 50);
    }
    property int strays: 0

    MediaPlayer {
        id: player
        source: root.source !== "" ? "file://" + root.source.split("/").map(encodeURIComponent).join("/") : ""
        loops: MediaPlayer.Infinite
        audioOutput: null
        videoOutput: output
        // Every seek of a standing one says "loaded" again.
        property bool opened: false
        onSourceChanged: {
            root.inStep = false;
            player.opened = false;
        }
        onMediaStatusChanged: {
            if (player.opened || player.mediaStatus !== MediaPlayer.LoadedMedia)
                return;
            player.opened = true;
            root.start();
        }
        onPositionChanged: root.compare()
    }
    VideoOutput {
        id: output
        anchors.fill: parent
        fillMode: VideoOutput.Stretch
    }
}
