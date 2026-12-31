pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.background.depth

/**
 * A cut-out of the user's own, put in its place by hand on Edit Mode's card, in the manner of
 * EditWallpaperFramingOverlay: drag it, pull a corner, turn it by its handle, wheel or pinch;
 * the dock below has the same as buttons. Its frame lives in the picture's own coordinates
 * (DepthPlaneChain), so it lands on the cut-out through any framing, and every gesture writes
 * OwnCutout's live values, which the wallpaper, the desktop and the lock preview draw.
 */
Item {
    id: root

    // The widgets window: whose card this is on.
    required property var host
    property real contentScale: 1
    property bool shown: true
    readonly property real unit: 1 / Math.max(0.05, root.contentScale)

    readonly property string screenName: root.host.editScreenName
    readonly property bool onLock: OwnCutout.placing === OwnCutout.lockKey
    readonly property var plane: DepthEffect.planes[root.screenName] ?? null
    readonly property var place: OwnCutout.live
    // Kept while this fades out.
    property string image: ""
    readonly property string imageNow: OwnCutout.placing !== "" ? (OwnCutout.savedFor(OwnCutout.placing)?.image ?? "") : ""
    onImageNowChanged: if (root.imageNow !== "") root.image = root.imageNow
    readonly property real aspect: OwnCutout.aspects[root.image] ?? 0
    readonly property bool ready: root.plane !== null && root.aspect > 0 && chain.frameWidth > 0
    readonly property bool failed: OwnCutout.broken[root.image] === true
    readonly property var wallpaper: SubjectPlacement.picture(chain.frameWidth, chain.frameHeight,
        root.onLock ? lockPicture.size.width : (root.plane?.fileWidth ?? 1), root.onLock ? lockPicture.size.height : (root.plane?.fileHeight ?? 1))

    LockPicture {
        id: lockPicture
        screenName: root.screenName
        plane: root.plane
        measured: root.onLock
    }

    // ── Gestures ─────────────────────────────────────────────────────────────
    // "" | "move" | "size" | "turn"
    property string gesture: ""
    property var startPlace: null
    property point startAt: Qt.point(0, 0)
    // What a snap landed on, for the lines: -1 none, else 0 start, 1 middle, 2 end.
    property int snapX: -1
    property int snapY: -1
    property bool snapTurn: false

    property string notice: ""
    function say(text) {
        root.notice = text;
        noticeTimer.restart();
    }
    Timer {
        id: noticeTimer
        interval: 2200
        onTriggered: root.notice = ""
    }

    function start(kind, x, y) {
        OwnCutout.begin();
        root.startPlace = SubjectPlacement.normalize(OwnCutout.live);
        root.startAt = stage.mapFromItem(root, x, y);
        root.gesture = kind;
    }
    function finish() {
        if (root.gesture === "")
            return;
        root.gesture = "";
        root.snapX = -1;
        root.snapY = -1;
        root.snapTurn = false;
        OwnCutout.end();
    }

    // The cut-out's corners on the card, at a placement.
    function bounds(place) {
        const b = SubjectPlacement.box(place, root.wallpaper, root.aspect);
        const cx = b.x + b.width / 2;
        const cy = b.y + b.height / 2;
        const a = place.angle * Math.PI / 180;
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
        for (const [sx, sy] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
            const dx = sx * b.width / 2;
            const dy = sy * b.height / 2;
            const p = stage.mapToItem(root, cx + dx * Math.cos(a) - dy * Math.sin(a), cy + dx * Math.sin(a) + dy * Math.cos(a));
            x0 = Math.min(x0, p.x);
            x1 = Math.max(x1, p.x);
            y0 = Math.min(y0, p.y);
            y1 = Math.max(y1, p.y);
        }
        return { "x0": x0, "y0": y0, "x1": x1, "y1": y1 };
    }
    // The nearest of an edge on the card's edge, or the middle on its middle.
    function nearest(low, high, length) {
        const reach = 8 * root.unit;
        const off = [-low, length / 2 - (low + high) / 2, length - high];
        let best = -1;
        for (const i of [1, 0, 2])
            if (Math.abs(off[i]) <= reach && (best === -1 || Math.abs(off[i]) < Math.abs(off[best])))
                best = i;
        return { "index": best, "shift": best === -1 ? 0 : off[best] };
    }
    function moveTo(x, y) {
        const to = stage.mapFromItem(root, x, y);
        const w = root.wallpaper;
        const free = SubjectPlacement.normalize(Object.assign({}, root.startPlace, {
            "x": root.startPlace.x + (to.x - root.startAt.x) / w.width,
            "y": root.startPlace.y + (to.y - root.startAt.y) / w.height
        }));
        const b = root.bounds(free);
        const sx = root.nearest(b.x0, b.x1, root.width);
        const sy = root.nearest(b.y0, b.y1, root.height);
        root.snapX = sx.index;
        root.snapY = sy.index;
        const from = stage.mapFromItem(root, 0, 0);
        const by = stage.mapFromItem(root, sx.shift, sy.shift);
        OwnCutout.update(Object.assign({}, free, {
            "x": free.x + (by.x - from.x) / w.width,
            "y": free.y + (by.y - from.y) / w.height
        }));
    }
    // A corner keeps the one across from it where it is.
    function sizeTo(x, y, sx, sy) {
        const at = stage.mapFromItem(root, x, y);
        const b = SubjectPlacement.box(root.startPlace, root.wallpaper, root.aspect);
        const a = root.startPlace.angle * Math.PI / 180;
        const dx = sx * b.width;
        const dy = sy * b.height;
        const across = Qt.point(dx * Math.cos(a) - dy * Math.sin(a), dx * Math.sin(a) + dy * Math.cos(a));
        const anchorX = b.x + b.width / 2 - across.x / 2;
        const anchorY = b.y + b.height / 2 - across.y / 2;
        const moved = (at.x - root.startAt.x) * across.x + (at.y - root.startAt.y) * across.y;
        const ratio = Math.max(0.01, 1 + moved / Math.max(1, across.x * across.x + across.y * across.y));
        root.sayLimit(root.startPlace.zoom * ratio);
        OwnCutout.update(SubjectPlacement.zoomAt(root.startPlace, root.wallpaper, root.startPlace.zoom * ratio, anchorX, anchorY));
    }
    function turnTo(x, y) {
        const at = stage.mapFromItem(root, x, y);
        const w = root.wallpaper;
        const cx = w.x + w.width * root.startPlace.x;
        const cy = w.y + w.height * root.startPlace.y;
        const by = (Math.atan2(at.y - cy, at.x - cx) - Math.atan2(root.startAt.y - cy, root.startAt.x - cx)) * 180 / Math.PI;
        const free = SubjectPlacement.turn(root.startPlace.angle + by);
        const step = Math.round(free / 15) * 15;
        root.snapTurn = Math.abs(free - step) <= 2;
        OwnCutout.update(Object.assign({}, root.startPlace, { "angle": root.snapTurn ? step : free }));
    }
    function sayLimit(zoom) {
        if (zoom > SubjectPlacement.zoomMax + 0.0001)
            root.say(Translation.tr("That is as big as it gets"));
        else if (zoom < SubjectPlacement.zoomMin - 0.0001)
            root.say(Translation.tr("That is as small as it gets"));
    }
    // Steps build on where the last one is still heading.
    function sizeBy(factor, atOnce) {
        const from = OwnCutout.target();
        root.sayLimit(from.zoom * factor);
        OwnCutout.step(Object.assign({}, from, { "zoom": from.zoom * factor }), atOnce ?? false);
    }
    function turnBy(degrees) {
        const from = OwnCutout.target();
        // Onto the next fifteenth, whatever a hand left behind.
        const next = degrees > 0 ? Math.floor(from.angle / 15 + 1.0001) * 15 : Math.ceil(from.angle / 15 - 1.0001) * 15;
        OwnCutout.step(Object.assign({}, from, { "angle": next }), false);
    }
    // By pixels of the card.
    function nudge(dx, dy, atOnce) {
        const from = OwnCutout.target();
        const zero = stage.mapFromItem(root, 0, 0);
        const by = stage.mapFromItem(root, dx, dy);
        OwnCutout.step(Object.assign({}, from, {
            "x": from.x + (by.x - zero.x) / root.wallpaper.width,
            "y": from.y + (by.y - zero.y) / root.wallpaper.height
        }), atOnce);
    }

    // ── Keyboard ─────────────────────────────────────────────────────────────
    // The desktop's canvas has the mode's keys; undo is the one of them that is wanted here.
    Component.onCompleted: root.forceActiveFocus()
    onShownChanged: if (!root.shown) root.host.focusCanvas()
    Keys.onPressed: event => {
        const step = event.modifiers & Qt.ShiftModifier ? 10 : 1;
        const by = { [Qt.Key_Left]: [-step, 0], [Qt.Key_Right]: [step, 0], [Qt.Key_Up]: [0, -step], [Qt.Key_Down]: [0, step] }[event.key];
        if (!root.ready || !root.shown)
            return;
        if (event.key === Qt.Key_Z && (event.modifiers & Qt.ControlModifier)) {
            if (!event.isAutoRepeat && (event.modifiers & Qt.ShiftModifier))
                GlobalStates.editRedo();
            else if (!event.isAutoRepeat)
                GlobalStates.editUndo();
        } else if (by)
            root.nudge(by[0], by[1], true);
        else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal)
            root.sizeBy(1.05);
        else if (event.key === Qt.Key_Minus)
            root.sizeBy(1 / 1.05);
        else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            OwnCutout.stopPlacing();
        else
            return;
        event.accepted = true;
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.ready
        hoverEnabled: true
        preventStealing: true
        cursorShape: root.gesture === "move" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: mouse => {
            root.forceActiveFocus();
            root.start("move", mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            if (root.gesture === "move")
                root.moveTo(mouse.x, mouse.y);
        }
        onReleased: root.finish()
        onCanceled: root.finish()
        onDoubleClicked: root.reset()
        // A wheel's notch resizes, or turns with Shift; two fingers move it.
        onWheel: wheel => {
            const ax = wheel.angleDelta.x;
            const ay = wheel.angleDelta.y;
            const threshold = Config.options.interactions.scrolling.mouseScrollDeltaThreshold ?? 120;
            const notch = Math.abs(ax) >= threshold || Math.abs(ay) >= threshold;
            if (notch && (wheel.modifiers & Qt.ShiftModifier))
                root.turnBy(ax + ay > 0 ? 1 : -1);
            else if (notch || (wheel.modifiers & Qt.ControlModifier))
                root.sizeBy(Math.pow(1.0008, ay !== 0 ? ay : ax), !notch);
            else
                root.nudge(wheel.pixelDelta.x || ax / 8, wheel.pixelDelta.y || ay / 8, true);
        }
    }
    PinchHandler {
        id: pinch
        target: null
        enabled: root.ready
        onActiveChanged: {
            if (pinch.active)
                root.start("size", pinch.centroid.position.x, pinch.centroid.position.y);
            else
                root.finish();
        }
        function follow() {
            if (!pinch.active || root.startPlace === null)
                return;
            const turned = Math.abs(pinch.activeRotation) > 6 ? pinch.activeRotation : 0;
            OwnCutout.update(Object.assign({}, root.startPlace, {
                "zoom": root.startPlace.zoom * pinch.activeScale,
                "angle": root.startPlace.angle + turned
            }));
        }
        onActiveScaleChanged: pinch.follow()
        onActiveRotationChanged: pinch.follow()
    }

    function reset() {
        if (SubjectPlacement.isDefault(OwnCutout.target()))
            return;
        OwnCutout.step(SubjectPlacement.normalize(null), false);
        root.say(Translation.tr("Back in the middle, as big as fits the wallpaper"));
    }

    // ── The frame ────────────────────────────────────────────────────────────
    DepthPlaneChain {
        id: chain
        anchors.fill: parent
        plane: root.plane
        bare: root.onLock && lockPicture.separate
        overviewController: root.host.overviewController
        containerEditMatrix: root.host.editMatrix
        containerScale: root.host.surfaceScale

        Item {
            id: stage
            anchors.fill: parent

            Item {
                id: frame
                readonly property var box: SubjectPlacement.box(root.place, root.wallpaper, Math.max(0.01, root.aspect))
                x: frame.box.x
                y: frame.box.y
                width: frame.box.width
                height: frame.box.height
                rotation: root.place.angle
                visible: root.ready
                opacity: root.shown ? 1 : 0
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.width: 2 * root.unit
                    border.color: Appearance.colors.colPrimary
                    radius: Appearance.rounding.unsharpen * root.unit
                    antialiasing: true
                }

                Repeater {
                    model: [[-1, -1], [1, -1], [1, 1], [-1, 1]]
                    Handle {
                        id: corner
                        required property var modelData
                        kind: "size"
                        x: (corner.modelData[0] + 1) / 2 * frame.width - corner.width / 2
                        y: (corner.modelData[1] + 1) / 2 * frame.height - corner.height / 2
                        // The arrow that runs the way this corner points on the card.
                        cursor: {
                            const a = root.place.angle * Math.PI / 180;
                            const dx = corner.modelData[0] * frame.width;
                            const dy = corner.modelData[1] * frame.height;
                            const px = dx * Math.cos(a) - dy * Math.sin(a);
                            const py = dx * Math.sin(a) + dy * Math.cos(a);
                            return px * py > 0 ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor;
                        }
                        onMoved: (x, y) => root.sizeTo(x, y, corner.modelData[0], corner.modelData[1])
                    }
                }

                Handle {
                    id: turner
                    kind: "turn"
                    symbol: "refresh"
                    dot: 28
                    // Over the top edge; in the middle when there is no room there.
                    readonly property bool above: {
                        root.width;
                        return root.ready && root.bounds(root.place).y0 > 52 * root.unit;
                    }
                    x: (frame.width - turner.width) / 2
                    y: turner.above ? -turner.height / 2 - 28 * root.unit
                        : (frame.height - turner.height) / 2
                    cursor: root.gesture === "turn" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onMoved: (x, y) => root.turnTo(x, y)
                }
            }
        }
    }

    component Handle: MouseArea {
        id: handle
        property string kind: ""
        property string symbol: ""
        property real dot: 14
        property int cursor: Qt.ArrowCursor
        signal moved(real x, real y)

        // The press takes a finger's room, the mark is what is seen of it.
        width: 40 * root.unit
        height: width
        hoverEnabled: true
        preventStealing: true
        cursorShape: handle.cursor
        onPressed: mouse => {
            root.forceActiveFocus();
            const p = handle.mapToItem(root, mouse.x, mouse.y);
            root.start(handle.kind, p.x, p.y);
        }
        onPositionChanged: mouse => {
            if (!handle.pressed || root.gesture !== handle.kind)
                return;
            const p = handle.mapToItem(root, mouse.x, mouse.y);
            handle.moved(p.x, p.y);
        }
        onReleased: root.finish()
        onCanceled: root.finish()

        Rectangle {
            anchors.centerIn: parent
            width: handle.dot * root.unit
            height: width
            radius: width / 2
            antialiasing: true
            color: handle.pressed ? Appearance.colors.colPrimaryActive : handle.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
            border.width: 2 * root.unit
            border.color: Appearance.colors.colOnPrimary
            scale: handle.pressed || handle.containsMouse ? 1.25 : 1
            Behavior on scale {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            Behavior on color {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
            }
            MaterialSymbol {
                anchors.centerIn: parent
                visible: handle.symbol !== ""
                text: handle.symbol
                iconSize: 18
                scale: root.unit
                color: Appearance.colors.colOnPrimary
            }
        }
    }

    // ── Where it snapped ─────────────────────────────────────────────────────
    component Guide: Rectangle {
        property bool lit: false
        color: Appearance.colors.colPrimary
        opacity: lit ? 0.9 : 0
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }
    Repeater {
        model: 3
        Guide {
            required property int index
            x: (root.width - width) * index / 2
            width: 2 * root.unit
            height: root.height
            lit: root.gesture === "move" && root.snapX === index
        }
    }
    Repeater {
        model: 3
        Guide {
            required property int index
            y: (root.height - height) * index / 2
            width: root.width
            height: 2 * root.unit
            lit: root.gesture === "move" && root.snapY === index
        }
    }

    // ── The coach line and the dock ──────────────────────────────────────────
    property real entrance: root.shown && root.settled ? 1 : 0
    property bool settled: false
    Timer {
        running: true
        interval: 16
        onTriggered: root.settled = true
    }
    readonly property var entranceMotion: root.shown ? Appearance.animation.elementMoveEnter : Appearance.animation.elementMoveExit
    Behavior on entrance {
        enabled: !Appearance.reducedMotion
        NumberAnimation {
            duration: root.entranceMotion.duration
            easing.type: root.entranceMotion.type
            easing.bezierCurve: root.entranceMotion.bezierCurve
        }
    }
    readonly property bool snapped: root.gesture !== "" && (root.snapX === 1 || root.snapY === 1 || root.snapTurn)
    readonly property string message: root.failed ? Translation.tr("This picture would not open. Choose another one in the panel")
        : root.notice !== "" ? root.notice
        : root.gesture === "turn" ? "%1°".arg(Math.round(root.place.angle))
        : root.gesture === "size" ? "%1%".arg(Math.round(root.place.zoom * 100))
        : root.snapped ? Translation.tr("Centred")
        : !root.ready ? Translation.tr("Opening the picture…") : ""

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24 * root.unit
        spacing: 12
        scale: root.unit
        transformOrigin: Item.Bottom
        opacity: root.entrance
        visible: opacity > 0
        transform: Translate {
            y: (1 - root.entrance) * 24
        }

        Rectangle {
            id: coach
            Layout.alignment: Qt.AlignHCenter
            readonly property Item content: root.message !== "" ? messageText : gestures
            implicitWidth: coach.content.implicitWidth + 36
            implicitHeight: 40
            radius: height / 2
            color: root.failed || root.notice !== "" ? Appearance.colors.colTertiaryContainer
                : root.message !== "" ? Appearance.colors.colPrimaryContainer : Appearance.m3colors.m3surfaceContainerHigh
            // Out of the hand's way while it moves with nothing to say.
            opacity: root.gesture === "move" && root.message === "" ? 0 : 1
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            Behavior on color {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
            }
            Behavior on implicitWidth {
                enabled: !Appearance.reducedMotion
                animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(this)
            }
            StyledRectangularShadow {
                target: coach
            }
            StyledText {
                id: messageText
                anchors.centerIn: parent
                visible: root.message !== ""
                text: root.message
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: root.failed || root.notice !== "" ? Appearance.colors.colOnTertiaryContainer : Appearance.colors.colOnPrimaryContainer
            }
            Row {
                id: gestures
                anchors.centerIn: parent
                visible: root.message === ""
                spacing: 16
                Repeater {
                    model: [
                        [Translation.tr("Drag"), Translation.tr("to move")],
                        [Translation.tr("Corners or wheel"), Translation.tr("to resize")],
                        [Translation.tr("Double-click"), Translation.tr("to reset")]
                    ]
                    Row {
                        id: token
                        required property var modelData
                        spacing: 4
                        StyledText {
                            text: token.modelData[0]
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.Bold
                            color: Appearance.colors.colOnSurface
                        }
                        StyledText {
                            text: token.modelData[1]
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnSurfaceVariant
                        }
                    }
                }
            }
        }

        Rectangle {
            id: dock
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: dockRow.implicitWidth + 16
            implicitHeight: 60
            radius: height / 2
            color: Appearance.m3colors.m3surfaceContainer
            StyledRectangularShadow {
                target: dock
            }
            // A press between the buttons is not a drag of what is under them.
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onWheel: wheel => wheel.accepted = true
            }

            RowLayout {
                id: dockRow
                anchors.centerIn: parent
                spacing: 12

                RowLayout {
                    spacing: 4
                    enabled: root.ready
                    DockButton {
                        symbol: "remove"
                        tip: Translation.tr("Smaller")
                        enabled: root.place.zoom > SubjectPlacement.zoomMin + 0.0001
                        onClicked: root.sizeBy(1 / 1.1)
                    }
                    DockButton {
                        implicitWidth: 72
                        label: "%1%".arg(Math.round(root.place.zoom * 100))
                        tip: Translation.tr("Back to 100%, as big as fits the wallpaper")
                        onClicked: OwnCutout.step(Object.assign({}, OwnCutout.target(), { "zoom": 1 }), false)
                    }
                    DockButton {
                        symbol: "add"
                        tip: Translation.tr("Bigger")
                        enabled: root.place.zoom < SubjectPlacement.zoomMax - 0.0001
                        onClicked: root.sizeBy(1.1)
                    }
                }
                RowLayout {
                    spacing: 4
                    enabled: root.ready
                    DockButton {
                        symbol: "rotate_left"
                        tip: Translation.tr("Turn left")
                        onClicked: root.turnBy(-1)
                    }
                    DockButton {
                        symbol: "rotate_right"
                        tip: Translation.tr("Turn right")
                        onClicked: root.turnBy(1)
                    }
                    DockButton {
                        symbol: "flip"
                        tip: Translation.tr("Mirror")
                        toggled: root.place.flip
                        onClicked: OwnCutout.step(Object.assign({}, OwnCutout.target(), { "flip": !root.place.flip }), false)
                    }
                    DockButton {
                        symbol: "center_focus_strong"
                        tip: Translation.tr("Centre")
                        enabled: Math.abs(root.place.x - 0.5) > 0.0005 || Math.abs(root.place.y - 0.5) > 0.0005
                        onClicked: OwnCutout.step(Object.assign({}, OwnCutout.target(), { "x": 0.5, "y": 0.5 }), false)
                    }
                    DockButton {
                        symbol: "restart_alt"
                        tip: Translation.tr("Reset size, place and turn")
                        enabled: !SubjectPlacement.isDefault(root.place)
                        onClicked: root.reset()
                    }
                }
                DockButton {
                    filled: true
                    implicitWidth: 80
                    label: Translation.tr("Done")
                    tip: Translation.tr("Leave it here")
                    onClicked: OwnCutout.stopPlacing()
                }
            }
        }
    }

    component DockButton: RippleButton {
        id: button
        property string symbol: ""
        property string label: ""
        property string tip: ""
        property bool filled: false
        readonly property color ink: !button.enabled ? Appearance.colors.colOnSurfaceVariant
            : button.filled ? Appearance.colors.colOnPrimary
            : button.toggled ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
        implicitWidth: 44
        implicitHeight: 44
        buttonRadius: height / 2
        colBackground: button.filled ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer
        colBackgroundHover: button.filled ? Appearance.colors.colPrimaryHover : Appearance.colors.colSecondaryContainerHover
        colRipple: button.filled ? Appearance.colors.colPrimaryActive : Appearance.colors.colSecondaryContainerActive
        colBackgroundToggled: Appearance.colors.colPrimaryContainer
        colBackgroundToggledHover: Appearance.colors.colPrimaryContainerHover
        colRippleToggled: Appearance.colors.colPrimaryContainerActive
        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                visible: button.symbol !== ""
                text: button.symbol
                iconSize: 20
                fill: button.toggled ? 1 : 0
                color: button.ink
            }
            StyledText {
                anchors.centerIn: parent
                visible: button.label !== ""
                text: button.label
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.DemiBold
                color: button.ink
            }
        }
        StyledToolTip {
            requireOverlay: false
            text: button.tip
        }
    }
}
