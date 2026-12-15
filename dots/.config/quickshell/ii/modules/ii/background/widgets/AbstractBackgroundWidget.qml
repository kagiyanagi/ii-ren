import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets.widgetCanvas
import qs.services
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.base
import "WidgetDragMath.js" as WidgetDragMath

/*
 * Base of every desktop widget: placement (free, least/most busy, lock-screen
 * centring), entry and exit, the lock fade and scale, and the colours widgets
 * draw in. The drag and resize gestures, centring and registration live in
 * the helpers under base/; the gesture methods LockSurface and subclasses call
 * stay here and forward to them.
 */
AbstractWidget {
    id: root
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    antialiasing: true
    smooth: true

    property string configEntryName: ""
    property var widgetInstance: null
    property bool isPreview: false
    // Hidden behind a window (HyprlandData.wallpaperCovered): ambient motion stops there.
    // A settings preview never asks, so the settings app starts no hyprctl queries.
    readonly property bool coveredByWindows: !root.isPreview && HyprlandData.wallpaperCovered(root.QsWindow.window?.screen?.name ?? "")
    property string styleOverride: widgetInstance ? (WidgetsRegistry.getStyleOverride(widgetInstance.widgetId) || "") : ""

    property int screenWidth: 1920
    property int screenHeight: 1080
    property int scaledScreenWidth: 1920
    property int scaledScreenHeight: 1080
    property real wallpaperScale: 1.0
    property var widgetListModel: null
    property var widgetSizes: ({})
    property int widgetSizesVersion: 0
    // The desktop's shared WidgetStateManager, set by WidgetDelegate. Null for
    // extension widgets and settings previews, which share no size map.
    property QtObject widgetStateManager: null
    // Whether the screen is locking or locked; WidgetDelegate wires Background's.
    property bool lockAnimationActive: GlobalStates.lockAnimationActive
    property var configEntry: widgetInstance !== null ? widgetInstance : (Config.options.background.widgets[configEntryName] || null)
    property string placementStrategy: isPreview ? "free" : (widgetInstance !== null ? (widgetInstance.placementStrategy || "free") : (configEntry ? configEntry.placementStrategy : "free"))
    property string lockBehavior: widgetInstance ? (widgetInstance.lockBehavior || "hide") : "hide"
    property bool visibleWhenLocked: lockBehavior === "keep" || lockBehavior === "center" || lockBehavior === "lockOnly"
    property bool forceCenter: (GlobalStates.lockScreenCentered || GlobalStates.workspaceRestoreInProgress) && lockBehavior === "center"

    WidgetLockCentering {
        id: centering
        widget: root
    }
    WidgetDragController {
        id: dragController
        widget: root
    }
    WidgetResizeController {
        id: resizeController
        widget: root
    }
    WidgetRegistration {
        id: registration
        widget: root
    }

    readonly property real effectiveScale: Math.max(0.001, root.scale)

    // Item.scale stretches content already rasterised, so a Canvas or layer comes
    // out jagged when scaled up: wrap it in `Supersampled { factor: root.renderScale }`.
    // The settled scale, not the live one, so transients never re-rasterise.
    readonly property real renderScale: Math.max(1, Math.min(3,
        _persistedInstanceScale * (Config.options.background.widgets.widgetsScale ?? 1.0)))
    readonly property real visualWidth: width * effectiveScale
    readonly property real visualHeight: height * effectiveScale
    readonly property real visualLeftOffset: width * (1.0 - effectiveScale) / 2.0
    readonly property real visualRightOffset: width * (1.0 + effectiveScale) / 2.0
    readonly property real visualTopOffset: height * (1.0 - effectiveScale) / 2.0
    readonly property real visualBottomOffset: height * (1.0 + effectiveScale) / 2.0

    readonly property real centeringX: (screenWidth - width) / 2 + centering.offsetX
    readonly property real centeringY: (screenHeight - height) / 2 + centering.offsetY

    onWidthChanged: registration.registerSize()
    onHeightChanged: registration.registerSize()
    onScaleChanged: registration.registerSize()
    onWidgetInstanceChanged: registration.registerSize()
    // The delegate's bindings land in no fixed order: register again once the
    // manager arrives, or a size recorded before it would never be announced.
    onWidgetStateManagerChanged: registration.registerSize()

    onForceCenterChanged: {
        root.animDuration = Math.round(450 * Appearance.animMultiplier);
        if (forceCenter) {
            lockAnimResetTimer.restart();
        } else {
            unlockAnimResetTimer.restart();
        }
    }
    Timer {
        id: lockAnimResetTimer
        interval: Math.round(450 * Appearance.animMultiplier)
        repeat: false
        onTriggered: { root.animDuration = Appearance.animation.elementMove.duration; }
    }
    Timer {
        id: unlockAnimResetTimer
        interval: Math.round(450 * Appearance.animMultiplier)
        repeat: false
        onTriggered: { root.animDuration = Appearance.animation.elementMove.duration; }
    }

    property real calculatedX: 0
    property real calculatedY: 0
    property real staggerDelay: 0

    // ── Entry / exit ─────────────────────────────────────────────────────────
    // The widget lands on its spot with the position Behavior still disabled
    // and grows in from there. `exiting` is set by WidgetStateManager one
    // animation before the model entry is dropped, so there is time to leave.
    property bool exiting: false
    property bool entryDone: isPreview
    property real entryProgress: isPreview ? 1 : 0
    Behavior on entryProgress {
        animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(root)
    }
    readonly property real lifecycleOpacity: exiting ? 0 : entryProgress
    // 0.92 → 1 on the way in, 0.94 on the way out: enough to read as arriving
    // and leaving without turning into a bounce.
    readonly property real lifecycleScale: exiting ? 0.94 : (0.92 + 0.08 * entryProgress)

    Timer {
        id: entryTimer
        interval: Math.max(1, root.staggerDelay)
        running: !root.isPreview
        repeat: false
        onTriggered: {
            root.entryDone = true;
            root.entryProgress = 1;
        }
    }
    property bool _pendingPosition: false

    // The lock screen is a placement of its own: `lockX`/`lockY` fall back to the
    // desktop pair (WidgetStateManager) until the widget is first moved there.
    readonly property bool usingLockPosition: GlobalStates.screenLocked && visibleWhenLocked && !forceCenter && widgetInstance !== null
    // Size is per-surface too, but a centred widget's position belongs to the
    // lock screen while its size is still its own.
    readonly property bool usingLockScale: GlobalStates.screenLocked && visibleWhenLocked && widgetInstance !== null
    readonly property real placedX: widgetInstance !== null ? (usingLockPosition ? widgetInstance.lockX : widgetInstance.x) : (configEntry ? configEntry.x : 0)
    readonly property real placedY: widgetInstance !== null ? (usingLockPosition ? widgetInstance.lockY : widgetInstance.y) : (configEntry ? configEntry.y : 0)
    property real targetX: isPreview ? 0 : (forceCenter ? centeringX : ((placementStrategy === "free" || placementStrategy === "draggable") ? WidgetDragMath.clamp(placedX, dragMinimumX(), dragMaximumX()) : calculatedX))
    property real targetY: isPreview ? 0 : (forceCenter ? centeringY : ((placementStrategy === "free" || placementStrategy === "draggable") ? WidgetDragMath.clamp(placedY, dragMinimumY(), dragMaximumY()) : calculatedY))
    property bool isDraggingOrSettling: false

    onIsPreviewChanged: {
        if (isPreview) {
            root.x = 0;
            root.y = 0;
        }
    }

    Component.onCompleted: {
        root.animateXPos = false;
        root.animateYPos = false;
        if (root.isPreview) {
            root.x = 0;
            root.y = 0;
        } else {
            root.x = root.targetX;
            root.y = root.targetY;
        }
        Qt.callLater(() => {
            root.animateXPos = !root.isDragging;
            root.animateYPos = !root.isDragging;
        });
        registration.syncDragTarget();
    }

    Timer {
        id: staggerTimer
        repeat: false
        onTriggered: {
            root._pendingPosition = false;
            if (!root.isDragging && !root.isDraggingOrSettling && !root.isPreview) {
                if (root.x !== root.targetX) root.x = root.targetX;
                if (root.y !== root.targetY) root.y = root.targetY;
            }
        }
    }

    Timer {
        id: settleTimer
        interval: 350
        repeat: false
        onTriggered: {
            root.isDraggingOrSettling = false;
            if (!root.isPreview) {
                if (root.x !== root.targetX) root.x = root.targetX;
                if (root.y !== root.targetY) root.y = root.targetY;
            }
        }
    }

    // A gesture owns the position from press to release: no stagger or settle
    // may move the widget under it. The gesture controllers call these.
    function _holdPlacement() {
        settleTimer.stop();
        staggerTimer.stop();
        _pendingPosition = false;
    }

    function _settlePlacement() {
        settleTimer.restart();
    }

    function _commitPosition(px, py) {
        if (isPreview)
            return;
        if (widgetInstance !== null) {
            Config.updateWidgetPosition(widgetInstance.id, px, py, root.usingLockPosition);
        } else if (configEntry) {
            configEntry.x = px;
            configEntry.y = py;
        }
    }

    readonly property bool isDragging: dragController.movementActive
    onIsDraggingChanged: {
        let canvas = findCanvas(root.parent);
        if (canvas) {
            canvas.draggingActive = isDragging;
        }
        if (!isDragging) {
            if (canvas) {
                canvas.snapLineX = -1;
                canvas.snapLineY = -1;
            }
        }
    }

    // ── Corner scale handle ──────────────────────────────────────────────────
    // Desktop-only: `lock.lockWidgetPositions` is the lock screen's own freeze,
    // checked by LockSurface's proxies, so one toggle never freezes both copies.
    readonly property bool _desktopPositionsLocked: Config.options.background.widgets.lockWidgetPositions ?? false
    readonly property bool _scaleHandleAvailable: !isPreview && draggable && widgetInstance !== null
    readonly property real _effectiveInstanceScale: resizeController.liveScaleOverride > 0 ? resizeController.liveScaleOverride : _persistedInstanceScale
    // Read from the config list, not the ListModel role: roles freeze at first
    // append, so models made before `scale` existed read back undefined.
    readonly property real _persistedInstanceScale: {
        const id = widgetInstance !== null ? widgetInstance.id : "";
        const list = Config.options.background.activeWidgets || [];
        let result = 1.0;
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === id) {
                // `lockScale` falls back to the desktop factor until the widget
                // is first resized on the lock screen, as lockX/lockY do.
                result = (root.usingLockScale ? (list[i].lockScale ?? list[i].scale) : list[i].scale) ?? 1.0;
                break;
            }
        }
        return result;
    }
    readonly property bool resizePreviewActive: resizeController.previewActive
    readonly property int resizePreviewPercent: resizeController.previewPercent

    // Scene coordinates, so LockSurface's proxy over the corner can push the lock
    // screen's pointer through the same gesture the desktop grip drives.
    function beginResizeGesture(sceneX, sceneY, shift) {
        resizeController.begin(sceneX, sceneY, shift);
    }

    function updateResizeGesture(sceneX, sceneY, shift) {
        resizeController.update(sceneX, sceneY, shift);
    }

    function endResizeGesture() {
        resizeController.end();
    }

    function resetScaleFromHandle() {
        resizeController.reset();
    }

    // ── Drag gesture ─────────────────────────────────────────────────────────
    // Scene coordinates for the same reason: a session lock surface sits above
    // every layer shell, so LockSurface forwards its pointer here, and both
    // surfaces cover the whole output, so their scene coordinates agree.
    function beginDragAt(sceneX, sceneY, ctrl) {
        dragController.begin(sceneX, sceneY, ctrl);
    }

    function moveDragTo(sceneX, sceneY, ctrl) {
        dragController.move(sceneX, sceneY, ctrl);
    }

    function endDrag(ctrl) {
        dragController.end(ctrl);
    }

    function cancelDrag() {
        dragController.cancel();
    }

    // ── Lock screen interaction ──────────────────────────────────────────────
    // A widget *used* on the lock screen sets `lockInteractive` and overrides these
    // (scene coordinates). Press returns whether it claimed the gesture; Move
    // returning false hands it back to the drag: "this turned out to be a move".
    property bool lockInteractive: false
    function lockPointerPress(sceneX, sceneY, button, modifiers) { return false; }
    function lockPointerMove(sceneX, sceneY) { return false; }
    function lockPointerRelease(sceneX, sceneY, button) {}
    function lockPointerCancel() {}
    function lockPointerHover(sceneX, sceneY) {}
    function lockPointerExit() {}

    // A widget whose content sits under its own hoverEnabled MouseArea swallows
    // the hover this widget needs to show its resize grip. Such a widget hands
    // it back through here.
    property bool contentHovered: false

    // Desktop-only entry points: the lock screen drives beginDragAt/moveDragTo
    // from its own proxy, so the desktop lock checked here never touches it.
    function beginPointerGesture(mouse) {
        if (_desktopPositionsLocked)
            return;
        const p = root.mapToItem(null, mouse.x, mouse.y);
        beginDragAt(p.x, p.y, mouse.modifiers & Qt.ControlModifier);
    }

    function updatePointerGesture(mouse) {
        if (!pressed || _desktopPositionsLocked)
            return;
        const p = root.mapToItem(null, mouse.x, mouse.y);
        moveDragTo(p.x, p.y, mouse.modifiers & Qt.ControlModifier);
    }

    onPressed: mouse => {
        if (mouse.button === Qt.RightButton && !isPreview) {
            GlobalStates.desktopMenuWidgetId = widgetInstance ? widgetInstance.id : configEntryName;
            GlobalStates.desktopMenuScreen = root.Window.window?.screen ?? Quickshell.screens[0];
            const gp = root.mapToItem(null, mouse.x, mouse.y);
            GlobalStates.desktopMenuX = gp.x;
            GlobalStates.desktopMenuY = gp.y;
            GlobalStates.desktopMenuOpen = true;
            return;
        }
        beginPointerGesture(mouse)
    }
    onPositionChanged: mouse => updatePointerGesture(mouse)

    onTargetXChanged: {
        if (!isDragging && !root.isDraggingOrSettling && !root.isPreview) {
            if (root.staggerDelay > 0) {
                root._pendingPosition = true;
                staggerTimer.interval = root.staggerDelay;
                staggerTimer.restart();
            } else {
                root.x = targetX;
            }
        }
    }
    onTargetYChanged: {
        if (!isDragging && !root.isDraggingOrSettling && !root.isPreview) {
            if (root.staggerDelay > 0) {
                root._pendingPosition = true;
                staggerTimer.interval = root.staggerDelay;
                staggerTimer.restart();
            } else {
                root.y = targetY;
            }
        }
    }


    visible: opacity > 0
    readonly property real lockOpacity: {
        if (lockBehavior === "lockOnly") return GlobalStates.lockScreenCentered ? 1 : 0;
        if (GlobalStates.lockScreenCentered && !visibleWhenLocked) return 0;
        return 1;
    }
    opacity: lockOpacity * lifecycleOpacity
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    readonly property real lockScaleFactor: lockBehavior === "center" ? 1.0 : (root.lockAnimationActive ? 0.85 : 1.0)
    // Lift while dragging: the widget rises a little off the wallpaper, which is
    // the only feedback that the grab took.
    property real dragLift: isDragging ? 1.03 : 1.0
    Behavior on dragLift {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(root)
    }
    scale: _effectiveInstanceScale * (Config.options.background.widgets.widgetsScale ?? 1.0)
        * lockScaleFactor * lifecycleScale * dragLift
    Behavior on scale {
        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
    }

    // The lock screen finds its drag proxy's widget through this. Keyed by
    // screen, because every output renders its own instance of every widget.
    readonly property string lockDragKey: (!isPreview && widgetInstance) ? `${root.QsWindow.window?.screen?.name ?? ""}|${widgetInstance.id}` : ""
    onLockDragKeyChanged: registration.syncDragTarget()

    function findCanvas(item) {
        var p = item
        while (p) {
            if (p.isWidgetCanvas === true) return p
            p = p.parent
        }
        return null
    }

    // Drag bounds keep the widget's visual (scaled) rect on screen.
    function dragMinimumX() {
        return -visualLeftOffset;
    }

    function dragMaximumX() {
        return Math.max(dragMinimumX(), scaledScreenWidth - visualRightOffset);
    }

    function dragMinimumY() {
        return -visualTopOffset;
    }

    function dragMaximumY() {
        return Math.max(dragMinimumY(), scaledScreenHeight - visualBottomOffset);
    }

    // Whether this widget type can be dragged at all, in principle. The desktop
    // and lock-screen locks are each applied at their own entry point (above,
    // and LockSurface's proxies), so one surface's lock never freezes the other.
    draggable: !isPreview && (placementStrategy === "free" || placementStrategy === "draggable")
    drag.target: undefined
    drag.threshold: 4
    preventStealing: true
    hoverEnabled: true
    cursorShape: (draggable && !_desktopPositionsLocked && containsPress) ? Qt.ClosedHandCursor : (draggable && !_desktopPositionsLocked) ? Qt.OpenHandCursor : Qt.ArrowCursor
    animateXPos: entryDone && !isDragging && !isDraggingOrSettling && (visibleWhenLocked || !GlobalStates.screenLocked)
    animateYPos: entryDone && !isDragging && !isDraggingOrSettling && (visibleWhenLocked || !GlobalStates.screenLocked)

    onReleased: mouse => root.endDrag(mouse.modifiers & Qt.ControlModifier)

    onCanceled: root.cancelDrag()

    property bool needsColText: false
    property color dominantColor: Appearance.colors.colPrimary
    property bool dominantColorIsDark: dominantColor.hslLightness < 0.5
    property color colText: {
        const onNormalBackground = (GlobalStates.lockScreenCentered && Config.options.lock.blur.enable)
        const adaptiveColor = ColorUtils.colorWithLightness(Appearance.colors.colPrimary, (dominantColorIsDark ? 0.8 : 0.12))
        return onNormalBackground ? Appearance.colors.colOnLayer0 : adaptiveColor;
    }
    property color colTextSecondary: {
        const onNormalBackground = (GlobalStates.lockScreenCentered && Config.options.lock.blur.enable)
        const adaptiveColor = ColorUtils.colorWithLightness(Appearance.colors.colSecondary, (dominantColorIsDark ? 0.8 : 0.12))
        return onNormalBackground ? Appearance.colors.colOnLayer0 : adaptiveColor;
    }
    property color colTextTertiary: {
        const onNormalBackground = (GlobalStates.lockScreenCentered && Config.options.lock.blur.enable)
        const adaptiveColor = ColorUtils.colorWithLightness(Appearance.colors.colTertiary, (dominantColorIsDark ? 0.8 : 0.12))
        return onNormalBackground ? Appearance.colors.colOnLayer0 : adaptiveColor;
    }

    property bool wallpaperIsVideo: Config.options.background.wallpaperPath.endsWith(".mp4") || Config.options.background.wallpaperPath.endsWith(".webm") || Config.options.background.wallpaperPath.endsWith(".mkv") || Config.options.background.wallpaperPath.endsWith(".avi") || Config.options.background.wallpaperPath.endsWith(".mov")
    property string wallpaperPath: wallpaperIsVideo ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath

    onWallpaperPathChanged: refreshPlacementIfNeeded()
    onPlacementStrategyChanged: refreshPlacementIfNeeded()
    Connections {
        target: Config
        function onReadyChanged() { refreshPlacementIfNeeded() }
    }
    function refreshPlacementIfNeeded() {
        if (isPreview) return;
        if (!Config.ready) return;
        if ((root.placementStrategy === "free" || root.placementStrategy === "draggable") && !root.needsColText) return;
        leastBusyRegionProc.wallpaperPath = root.wallpaperPath;
        leastBusyRegionProc.running = false;
        leastBusyRegionProc.running = true;
    }
    Process {
        id: leastBusyRegionProc
        property string wallpaperPath: root.wallpaperPath
        // TODO: make these less arbitrary
        property int contentWidth: 300
        property int contentHeight: 300
        property int horizontalPadding: 200
        property int verticalPadding: 200
        command: [Quickshell.shellPath("scripts/images/least-busy-region-venv.sh") // Comments to force the formatter to break lines
            , "--screen-width", Math.round(root.scaledScreenWidth) //
            , "--screen-height", Math.round(root.scaledScreenHeight) //
            , "--width", contentWidth //
            , "--height", contentHeight //
            , "--horizontal-padding", horizontalPadding //
            , "--vertical-padding", verticalPadding //
            , wallpaperPath //
            , ...(root.placementStrategy === "mostBusy" || root.placementStrategy === "most_busy" ? ["--busiest"] : [])
            // "--visual-output",
        ]
        stdout: StdioCollector {
            id: leastBusyRegionOutputCollector
            onStreamFinished: {
                const output = leastBusyRegionOutputCollector.text;
                // console.log("[Background] Least busy region output:", output)
                if (output.length === 0) return;
                let parsedContent;
                try {
                    parsedContent = JSON.parse(output);
                } catch (e) {
                    return; // the script died mid-line: stay where the widget is
                }
                root.dominantColor = parsedContent.dominant_color || Appearance.colors.colPrimary;
                root.calculatedX = parsedContent.center_x * root.wallpaperScale - root.width / 2;
                root.calculatedY  = parsedContent.center_y * root.wallpaperScale - root.height / 2;
            }
        }
    }

    WidgetResizeReadout {
        z: 98
        widget: root
    }

    WidgetResizeGrip {
        z: 99
        widget: root
    }
}
