import QtQuick
import qs.services
import qs.modules.common

/**
 * How much of the plan is spent, worked out for the ring under the message box and the card it
 * opens. The numbers are the agent's own account of itself (AgentService "Plan limits"), never
 * read from a login; a login with no plan has none. Replies push what they spent, and while
 * somebody can see them it asks again every minute: a window also moves with time.
 */
QtObject {
    id: root

    /** The tab is on screen. */
    property bool watching: false

    readonly property var windows: AgentService.limitWindows
    readonly property bool known: root.windows.length > 0
    // Nearest its cap among those that limit the model in use: an Antigravity chat on
    // Gemini is not held back by its Claude allowance.
    readonly property var nearest: {
        let best = null;
        for (const window of root.windows) {
            if (window.counts && (best === null || window.used > best.used))
                best = window;
        }
        return best ?? root.windows[0] ?? null;
    }
    readonly property int percent: root.nearest?.used ?? 0

    // Groups in the agent's order, each with its windows; one unnamed group for a single allowance.
    readonly property var groups: {
        const out = [];
        for (const window of root.windows) {
            let group = out.find(entry => entry.name === (window.group ?? ""));
            if (!group) {
                group = { "name": window.group ?? "", "windows": [] };
                out.push(group);
            }
            group.windows.push(window);
        }
        return out;
    }

    readonly property string summary: {
        if (!root.nearest)
            return "";
        const reset = root.resetText(root.nearest);
        const line = Translation.tr("%1 limit: %2% used").arg(root.nearest.label).arg(root.nearest.used);
        return reset.length > 0 ? `${line}\n${reset}` : line;
    }

    // "Resets in" has to stay true while it is on screen. A minute is all the copy has.
    property real now: Date.now()

    function refresh(): void {
        root.now = Date.now();
        AgentService.refreshUsageLimits(true);
    }
    onWatchingChanged: if (root.watching) root.refresh()
    onWindowsChanged: root.now = Date.now()

    property Timer _clock: Timer {
        interval: 60000
        repeat: true
        running: root.watching && root.known
        onTriggered: root.refresh()
    }

    function high(used: int): bool {
        return used >= 90;
    }
    function duration(ms: real): string {
        const minutes = Math.max(1, Math.round(ms / 60000));
        const days = Math.floor(minutes / 1440);
        const hours = Math.floor((minutes % 1440) / 60);
        if (days > 0)
            return hours > 0 ? Translation.tr("%1d %2h").arg(days).arg(hours) : Translation.tr("%1d").arg(days);
        if (hours > 0)
            return minutes % 60 > 0 ? Translation.tr("%1h %2m").arg(hours).arg(minutes % 60) : Translation.tr("%1h").arg(hours);
        return Translation.tr("%1m").arg(minutes);
    }
    function resetText(window: var): string {
        if (!window?.resets_at)
            return "";
        const left = window.resets_at * 1000 - root.now;
        return left <= 0 ? Translation.tr("Resets now") : Translation.tr("Resets in %1").arg(root.duration(left));
    }
    /** How much of the window has gone by, 0 to 1; -1 when its length is unknown. */
    function elapsed(window: var): real {
        if (!window?.resets_at || !window?.minutes)
            return -1;
        return Math.max(0, Math.min(1, 1 - (window.resets_at * 1000 - root.now) / (window.minutes * 60000)));
    }
    /** More than 5 points past an even spend is ahead of pace. */
    function paceText(window: var): string {
        const gone = root.elapsed(window);
        if (gone < 0)
            return "";
        const gap = window.used - gone * 100;
        return gap > 5 ? Translation.tr("ahead of pace") : gap < -5 ? Translation.tr("under pace") : Translation.tr("on pace");
    }
}
