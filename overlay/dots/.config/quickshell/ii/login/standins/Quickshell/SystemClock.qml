import QtQuick

/** Quickshell's clock: `date` changes on the turn of the second or the minute, not some time in it. */
QtObject {
    id: root

    enum Precision {
        Hours,
        Minutes,
        Seconds
    }
    property bool enabled: true
    property int precision: SystemClock.Seconds
    property date date: new Date()

    readonly property int step: root.precision === SystemClock.Seconds ? 1000 : 60000
    onStepChanged: root.turn()
    onEnabledChanged: root.turn()
    function turn(): void {
        root.date = new Date();
        ticker.interval = root.step - Date.now() % root.step + 2;
        if (root.enabled)
            ticker.restart();
        else
            ticker.stop();
    }
    readonly property Timer ticker: Timer {
        id: ticker
        onTriggered: root.turn()
    }
    Component.onCompleted: root.turn()
}
