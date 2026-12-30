pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

/**
 * The music's loudness in 32 bands, 30 times a second, for the bar and the dock.
 * CavaService listens from its first use for as long as anything plays; this one only
 * while an AudioTap wants it, so a hidden dock or a bar without the widget costs nothing.
 */
Singleton {
    id: root

    property int listeners: 0
    readonly property bool listening: root.listeners > 0
    // 0..1 per band; replaced with each sample, empty while nobody listens.
    property var bands: []

    /** The loudest of slice `index` of `count`, so any number of bars shows the whole range. */
    function level(index: int, count: int): real {
        const n = root.bands.length;
        if (n === 0 || count <= 0)
            return 0;
        const from = Math.floor(index * n / count);
        const to = Math.max(from + 1, Math.floor((index + 1) * n / count));
        let loudest = 0;
        for (let i = from; i < to && i < n; i++)
            loudest = Math.max(loudest, root.bands[i]);
        return loudest;
    }

    Process {
        id: cava
        command: ["cava", "-p", FileUtils.trimFileProtocol(Directories.scriptPath) + "/cava/raw_output_config.txt"]
        stdout: SplitParser {
            onRead: data => {
                const points = [];
                for (const field of data.split(";")) {
                    const value = parseFloat(field);
                    if (!isNaN(value))
                        points.push(Math.max(0, Math.min(1, value / 1000)));
                }
                root.bands = points;
            }
        }
        onRunningChanged: if (!cava.running) root.bands = []
    }
    onListeningChanged: cava.running = root.listening
    // One that will not start, or dies, is asked again slowly.
    Timer {
        interval: 5000
        repeat: true
        running: root.listening && !cava.running
        onTriggered: cava.running = true
    }
}
