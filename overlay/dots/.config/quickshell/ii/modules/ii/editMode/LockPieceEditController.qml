pragma ComponentBehavior: Bound
import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import "../background/widgets/WidgetDragMath.js" as WidgetDragMath

/**
 * Moves the lock screen's pieces on Edit Mode's Lock screen tab, the way the desktop's
 * widgets move: the same lattice, guides, arrow keys, history and menu. A piece is moved by
 * LockSurface (`heldPiece`) while it is in the hand; only letting go writes its place.
 */
Item {
    id: root

    required property Item surface
    // The desktop's canvas in the same window: its lattice and guides serve both.
    readonly property var canvas: root.surface.previewHost?.editCanvas ?? null
    readonly property string screenName: root.surface.previewHost?.editScreenName ?? ""

    // `size` is the setting the corner grip drives, `per` what one step of it is worth.
    readonly property var catalog: ({
        "clock": { "title": Translation.tr("Lock clock"), "symbol": "schedule", "page": "widgets/LockClockConfig.qml",
            "size": { "section": "clock", "key": "size", "from": 0.4, "to": 2.5, "step": 0.05 } },
        "tiles": { "title": Translation.tr("Lock widgets"), "symbol": "widgets", "page": "widgets/LockWidgetsConfig.qml",
            "size": { "section": "widgets", "key": "scale", "from": 0.7, "to": 1.6, "step": 0.05 } },
        "cards": { "title": Translation.tr("Notifications and media"), "symbol": "notifications", "page": "widgets/LockscreenNotificationsConfig.qml",
            "size": { "section": "notifications", "key": "zoomPercent", "from": 50, "to": 200, "step": 5 } },
        "field": { "title": Translation.tr("Password field"), "symbol": "password", "page": "widgets/LockLayoutConfig.qml", "pressed": true,
            "size": { "section": "layout", "key": "fieldWidth", "from": 240, "to": 640, "step": 20 } },
        "left": { "title": Translation.tr("Status toolbar"), "symbol": "battery_full", "page": "", "pressed": true },
        "right": { "title": Translation.tr("Power toolbar"), "symbol": "power_settings_new", "page": "", "pressed": true },
        "sports": { "title": Translation.tr("Sports"), "symbol": "sports_soccer", "page": "" }
    })
    readonly property var ids: Object.keys(root.catalog)

    property string selectedPiece: ""
    property string menuPiece: ""
    property real menuX: 0
    property real menuY: 0
    readonly property string movingPiece: root.surface.heldPiece

    Component.onCompleted: GlobalStates.editLockPieces = root
    Component.onDestruction: {
        root.cancel();
        if (GlobalStates.editLockPieces === root)
            GlobalStates.editLockPieces = null;
    }

    function item(piece: string): Item {
        return root.surface.pieces[piece];
    }
    function select(piece: string): void {
        if (root.selectedPiece === piece)
            return;
        root.flushNudge();
        root.selectedPiece = "";
        if (piece !== "")
            root.canvas?.clearSelection();
        root.selectedPiece = piece;
    }
    function isPlaced(piece: string): bool {
        return root.surface.places[piece] !== undefined;
    }

    // ── The menu, drawn by the chrome (EditLockMenu) ─────────────────────────
    function openMenu(piece: string, scenePoint: point): void {
        root.cancel();
        root.select(piece);
        GlobalStates.closeDesktopMenu();
        GlobalStates.closeEditWidgetMenu();
        GlobalStates.closeEditBarMenu();
        root.menuX = scenePoint.x;
        root.menuY = scenePoint.y;
        root.menuPiece = piece;
    }
    function closeMenu(): void {
        root.menuPiece = "";
    }

    // ── Moving ───────────────────────────────────────────────────────────────
    readonly property int gridStep: Math.max(1, root.canvas?.alignmentGridStep ?? 10)
    readonly property bool gridOn: Config.options.background.widgets.enableGrid
    readonly property bool snapOn: Config.options.background.widgets.enableSnap
    readonly property int snapEnter: 18
    readonly property int snapExit: 32
    property var drag: null

    // The pointer in the surface's own coordinates, through the mode's shrink.
    function toSurface(scenePoint: point): point {
        return root.surface.mapFromItem(null, scenePoint.x, scenePoint.y);
    }

    function press(piece: string, scenePoint: point): void {
        const at = root.toSurface(scenePoint);
        const item = root.item(piece);
        root.flushNudge();
        root.closeMenu();
        root.drag = {
            "piece": piece, "pressX": at.x, "pressY": at.y, "moving": false,
            "x": { "origin": item.x, "anchor": item.x, "cell": Math.round(item.x / root.gridStep) * root.gridStep, "held": null },
            "y": { "origin": item.y, "anchor": item.y, "cell": Math.round(item.y / root.gridStep) * root.gridStep, "held": null }
        };
    }

    function move(scenePoint: point, precise: bool): void {
        const drag = root.drag;
        if (!drag)
            return;
        const at = root.toSurface(scenePoint);
        const item = root.item(drag.piece);
        if (!drag.moving) {
            if (Math.hypot(at.x - drag.pressX, at.y - drag.pressY) < 4)
                return;
            drag.moving = true;
            root.select(drag.piece);
            root.hold(drag.piece, item.x, item.y);
            GlobalStates.editBarDragActive = true;
            if (root.canvas)
                root.canvas.draggingActive = true;
        }
        const others = precise || !root.snapOn ? null : root.rects(drag.piece);
        const x = root.along(drag.x, drag.x.origin + at.x - drag.pressX, item.width, root.surface.width,
            others?.map(rect => [rect.x, rect.x + rect.width]), precise);
        const y = root.along(drag.y, drag.y.origin + at.y - drag.pressY, item.height, root.surface.height,
            others?.map(rect => [rect.y, rect.y + rect.height]), precise);
        root.surface.heldX = x;
        root.surface.heldY = y;
        root.guide(drag.x.held?.guide ?? -1, drag.y.held?.guide ?? -1);
    }

    // One axis of a move: the lattice, unless a guide is near enough to hold it.
    function along(axis: var, wanted: real, size: real, extent: real, others: var, precise: bool): real {
        const most = Math.max(0, extent - size);
        const raw = WidgetDragMath.clamp(wanted, 0, most);
        if (precise) {
            axis.anchor = raw;
            axis.cell = Math.round(raw / root.gridStep) * root.gridStep;
            axis.held = null;
            return raw;
        }
        const grid = WidgetDragMath.advanceGrid(raw, axis.anchor, axis.cell, root.gridStep, 0, most);
        axis.anchor = grid.anchor;
        axis.cell = grid.value;
        if (!others)
            return root.gridOn ? axis.cell : raw;
        if (axis.held && WidgetDragMath.shouldHoldSnap(raw, axis.held.target, root.snapExit))
            return axis.held.target;
        const margin = root.surface.edgeMargin;
        const lines = [[extent / 2, extent / 2 - size / 2], [margin, margin], [extent - margin, extent - margin - size]];
        for (const [near, far] of others) {
            const middle = (near + far) / 2;
            lines.push([near, near], [far, far - size], [middle, middle - size / 2],
                [far + root.gridStep, far + root.gridStep], [near - root.gridStep, near - root.gridStep - size]);
        }
        axis.held = WidgetDragMath.nearestValidCandidate(lines.map(([guide, target]) =>
            ({ "guide": guide, "target": target, "distance": Math.abs(raw - target) })), 0, most, root.snapEnter);
        return axis.held ? axis.held.target : root.gridOn ? axis.cell : raw;
    }

    // What else stands on the lock: the other pieces, and the desktop widgets kept on it.
    function rects(piece: string): var {
        const found = root.ids.filter(id => id !== piece && root.shown(id)).map(id => root.item(id));
        if (!root.canvas)
            return found;
        for (const widget of root.canvas.widgetsUnder(root.canvas, []))
            if (widget.visible && widget.opacity > 0)
                found.push(root.canvas.widgetVisualRect(widget));
        return found;
    }
    function shown(piece: string): bool {
        const item = root.item(piece);
        return item.visible && item.width > 1 && item.height > 1;
    }

    function guide(x: real, y: real): void {
        if (!root.canvas)
            return;
        root.canvas.snapLineX = x;
        root.canvas.snapLineY = y;
    }

    function hold(piece: string, x: real, y: real): void {
        root.surface.heldX = x;
        root.surface.heldY = y;
        if (piece === "cards")
            root.item(piece).pickUp();
        root.surface.heldPiece = piece;
    }
    // Written first: the piece then stands where it was let go, with nothing to travel.
    function commit(piece: string): void {
        root.write(piece, root.placeAt(piece, root.surface.heldX, root.surface.heldY));
        root.surface.heldPiece = "";
    }
    function placeAt(piece: string, x: real, y: real): var {
        const item = root.item(piece);
        const share = (at, room) => room <= 1 ? 0.5 : WidgetDragMath.clamp(at / room, 0, 1);
        return { "x": share(x, root.surface.width - item.width), "y": share(y, root.surface.height - item.height) };
    }
    // What hangs under the clock stays where it is when only the clock was moved.
    function write(piece: string, place: var): void {
        const changes = { [piece]: place };
        if (piece === "clock")
            for (const id of root.surface.underClock)
                if (!root.isPlaced(id) && root.shown(id))
                    changes[id] = root.placeAt(id, root.item(id).x, root.item(id).y);
        Config.setLockPlaces(changes);
    }

    function endMove(): void {
        root.drag = null;
        GlobalStates.editBarDragActive = false;
        root.guide(-1, -1);
        if (root.canvas)
            root.canvas.draggingActive = false;
    }
    function drop(): void {
        const drag = root.drag;
        if (!drag)
            return;
        root.endMove();
        if (!drag.moving)
            root.select(drag.piece);
        else if (GlobalStates.editMode)
            root.commit(drag.piece);
        else
            root.surface.heldPiece = "";
    }
    function cancel(): void {
        nudgeCommit.stop();
        root.surface.heldPiece = "";
        if (root.drag)
            root.endMove();
    }

    // ── Arrow keys (WidgetCanvas) ────────────────────────────────────────────
    // A held key is one move and one step back.
    function nudge(dx: int, dy: int): void {
        const piece = root.selectedPiece;
        if (root.drag || !root.shown(piece))
            return;
        const item = root.item(piece);
        if (root.surface.heldPiece !== piece)
            root.hold(piece, item.x, item.y);
        const step = (at, way, most) => way === 0 ? at
            : WidgetDragMath.clamp(Math.round((at + way * root.gridStep) / root.gridStep) * root.gridStep, 0, most);
        root.surface.heldX = step(root.surface.heldX, dx, Math.max(0, root.surface.width - item.width));
        root.surface.heldY = step(root.surface.heldY, dy, Math.max(0, root.surface.height - item.height));
        nudgeCommit.restart();
    }
    function flushNudge(): void {
        if (!nudgeCommit.running)
            return;
        nudgeCommit.stop();
        root.commit(root.surface.heldPiece);
    }
    Timer {
        id: nudgeCommit
        interval: 400
        onTriggered: root.commit(root.surface.heldPiece)
    }

    // ── From the menu ────────────────────────────────────────────────────────
    function centre(piece: string, horizontal: bool): void {
        const place = root.placeAt(piece, root.item(piece).x, root.item(piece).y);
        root.write(piece, horizontal ? { "x": 0.5, "y": place.y } : { "x": place.x, "y": 0.5 });
    }

    Connections {
        target: GlobalStates
        function onEditModeChanged(): void {
            if (!GlobalStates.editMode) {
                root.closeMenu();
                root.cancel();
            }
        }
        function onEditBarDragCancel(): void {
            root.cancel();
        }
        function onEditHistoryWillReplay(): void {
            root.flushNudge();
        }
    }

    Repeater {
        model: root.ids
        LockPieceEditItem {
            required property string modelData
            pieces: root
            piece: modelData
        }
    }
}
