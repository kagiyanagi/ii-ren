import QtQuick
import Quickshell.Io

/**
 * A Process for a helper that runs for as long as `wanted`, and starts again if it exits
 * on its own: a plain `running: <binding>` stays false after a crash. Restarts wait 1s,
 * doubling to a minute; a minute of uptime resets that.
 *
 * Set `args`, not `command`: the helper runs under setpriv --pdeathsig, so it goes when
 * the shell does, even a killed one.
 */
Process {
    id: root

    property bool wanted: true
    required property list<string> args
    property int _wait: 1000

    command: ["setpriv", "--pdeathsig", "TERM", "--", ...root.args]

    Component.onCompleted: root.running = root.wanted
    onWantedChanged: {
        retry.stop();
        root.running = root.wanted;
    }
    onRunningChanged: root.running ? healthy.restart() : healthy.stop()
    onExited: if (root.wanted) retry.restart()

    property Timer _retry: Timer {
        id: retry
        interval: root._wait
        onTriggered: {
            root._wait = Math.min(root._wait * 2, 60000);
            if (root.wanted) root.running = true;
        }
    }
    property Timer _healthy: Timer {
        id: healthy
        interval: 60000
        onTriggered: root._wait = 1000
    }
}
