import QtQuick
import qs.services

/**
 * The lyric line being sung, for widgets with room for one. `singing` is false before the
 * first line and in long instrumental parts, when such a widget shows the title instead.
 */
QtObject {
    id: root

    property bool enabled: true
    // A gap shorter than this keeps the last line, or the title would flash between verses.
    readonly property real shortGap: 6

    readonly property int index: {
        if (!root.enabled || !LyricsService.hasSyncedLines)
            return -1;
        const lines = LyricsService.syncedLines;
        let at = LyricsService.currentIndex;
        if (at >= 0 && root.wordsOf(lines[at]) === "" && LyricsService.getLineDuration(at) < root.shortGap)
            at--;
        return at >= 0 && root.wordsOf(lines[at]) !== "" ? at : -1;
    }
    readonly property bool singing: root.index >= 0
    readonly property string text: root.singing ? root.wordsOf(LyricsService.syncedLines[root.index]) : ""
    readonly property int durationMs: root.singing ? Math.round(LyricsService.getLineDuration(root.index) * 1000) : 0

    // A line of only notes is a gap too.
    function wordsOf(line: var): string {
        const words = String(line?.text ?? "").trim();
        return /^[♪♫♬\s]*$/.test(words) ? "" : words;
    }

    onEnabledChanged: if (root.enabled) LyricsService.initiliazeLyrics()
    Component.onCompleted: if (root.enabled) LyricsService.initiliazeLyrics()
}
