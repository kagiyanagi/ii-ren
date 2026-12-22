pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import QtQuick
import Quickshell

/**
 * Where the floating corner cards sit: notifications, Fast Pair and the
 * connected card, the copy card, the screenshot preview and the other
 * corner popups. Each reports its corner, screen and height through a
 * CornerSlot; the newest takes the corner and the rest step away from it,
 * so none covers another. Edges clear the bar, a pinned dock, the wrapped
 * frame and an open sidebar, the sidebar on its own animated width so a
 * card moves with it.
 */
Singleton {
    id: root

    // The notification list's own spacing, so a stack reads as one column.
    readonly property real gap: 8
    property var entries: ({})
    property int _seq: 0

    function nextSeq(): int {
        root._seq += 1;
        return root._seq;
    }

    function report(key: string, screenName: string, corner: string, extent: real, seq: int): void {
        const old = root.entries[key];
        if (old && old.screen === screenName && old.corner === corner && old.extent === extent && old.seq === seq)
            return;
        const next = Object.assign({}, root.entries);
        next[key] = { screen: screenName, corner: corner, extent: extent, seq: seq };
        root.entries = next;
    }

    function withdraw(key: string): void {
        if (!(key in root.entries))
            return;
        const next = Object.assign({}, root.entries);
        delete next[key];
        root.entries = next;
    }

    // How far from its corner `key` sits: everything newer in that corner first.
    function offsetFor(key: string): real {
        const all = root.entries;
        const me = all[key];
        if (!me)
            return 0;
        let offset = 0;
        for (const other in all) {
            const o = all[other];
            if (other === key || o.screen !== me.screen || o.corner !== me.corner || o.extent <= 0 || o.seq < me.seq)
                continue;
            offset += o.extent + root.gap;
        }
        return offset;
    }

    // The distance from a screen edge to where a corner card may start.
    function edgeMargin(screenName: string, side: string): real {
        let margin = Math.max(Appearance.sizes.hyprlandGapsOut, Appearance.rounding.windowRounding * 0.5);
        const barVertical = Config.options.bar.vertical ?? false;
        const barSide = barVertical ? (Config.options.bar.bottom ? "right" : "left") : (Config.options.bar.bottom ? "bottom" : "top");
        if (GlobalStates.barOpen && side === barSide)
            margin += barVertical ? (Config.options.bar.sizes.width ?? Appearance.sizes.verticalBarWidth) : (Config.options.bar.sizes.height ?? Appearance.sizes.barHeight);
        else if (Config.options.appearance.fakeScreenRounding === 3)
            margin += Config.options.appearance.wrappedFrameThickness;
        const dock = (Config.options.dock?.enable ?? true) ? (GlobalStates.dockInsets[screenName] ?? null) : null;
        if (dock && dock.side === side)
            margin += dock.reserved ?? 0;
        if (screenName !== "") {
            if (side === "left" && GlobalStates.effectiveLeftMonitor === screenName)
                margin += GlobalStates.animatedLeftSidebarWidth;
            else if (side === "right" && GlobalStates.effectiveRightMonitor === screenName)
                margin += GlobalStates.animatedRightSidebarWidth;
        }
        return margin;
    }
}
