pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import "shapes/material-shapes.js" as MaterialShapes
import "shapes/shapes/rounded-polygon.js" as RoundedPolygon
import "ShapeMorphCache.js" as ShapeMorphCache

/**
 * Android's pull to refresh (Compose PullToRefreshBox, Expressive LoadingIndicator) on a
 * flickable. Dragged or two-finger scrolled down past its top, the content holds still
 * and a primary-container circle slides out from under the top edge, a circle inside it
 * turning into a soft burst as the pull nears the threshold. Let go past it and `refresh`
 * fires; the indicator holds at the threshold, loading, until `refreshing` ends.
 * trigger() is the same refresh for a key. Disabled, it pulls nothing.
 */
Item {
    id: root

    required property Flickable flickable
    // The work refresh() started is still running. Read only for a refresh started here,
    // so work that runs on its own never brings the indicator out.
    property bool refreshing: false
    signal refresh()

    // PullToRefreshDefaults: PositionalThreshold, the same IndicatorMaxDistance, and
    // DragMultiplier 0.5 (a flickable's drag past its bounds is halved already).
    readonly property real threshold: 80
    readonly property real dragMultiplier: 0.5
    // How far out the indicator is, in thresholds: 0 hidden, 1 at the threshold, at most 2
    property real distanceFraction: 0
    // The pull so far, already halved
    property real pulled: 0
    property bool pulling: false
    property bool holding: false
    // Out or on its way: a loading bar for the same work stands down meanwhile
    readonly property bool active: root.holding || root.distanceFraction > 0

    parent: root.flickable
    anchors.fill: parent
    z: 1

    // AOSP calculateVerticalOffset: the pull itself up to the threshold, then a tension
    // that gives at most one more threshold for two more of pull.
    function offsetFor(pull: real): real {
        if (pull <= root.threshold)
            return pull;
        const t = Math.min(2, Math.max(0, pull / root.threshold - 1));
        return root.threshold * (1 + t - t * t / 4);
    }

    function follow(pull: real): void {
        settleAnim.stop();
        root.pulling = true;
        root.pulled = Math.max(0, pull);
        root.distanceFraction = root.offsetFor(root.pulled) / root.threshold;
    }

    function release(): void {
        if (!root.pulling)
            return;
        root.pulling = false;
        const armed = root.pulled > root.threshold;
        root.pulled = 0;
        if (armed)
            root.trigger();
        else
            root.settle();
    }

    function trigger(): void {
        if (!root.enabled || root.holding)
            return;
        root.holding = true;
        root.refresh();
        // Nothing started (it was refused, or done at once): nothing to hold for
        if (!root.refreshing)
            root.holding = false;
        root.settle();
    }

    function settle(): void {
        settleAnim.stop();
        // AOSP moves it on Animatable's default spring (ζ 1, stiffness 1500): default
        // effects. Going away is an exit.
        settleAnim.spec = root.holding ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
        settleAnim.to = root.holding ? 1 : 0;
        settleAnim.start();
    }

    onRefreshingChanged: {
        if (root.refreshing || !root.holding)
            return;
        root.holding = false;
        if (!root.pulling)
            root.settle();
    }

    onEnabledChanged: {
        if (root.enabled)
            return;
        root.pulling = false;
        root.pulled = 0;
        root.holding = false;
        root.settle();
    }

    NumberAnimation {
        id: settleAnim
        property QtObject spec: Appearance.animation.elementMoveFast
        target: root
        property: "distanceFraction"
        duration: settleAnim.spec.duration
        easing.type: settleAnim.spec.type
        easing.bezierCurve: settleAnim.spec.bezierCurve
    }

    // At the top the content stops dead and the drag past it only reads as overshoot, so
    // the list holds still under the indicator as Compose's does. Elsewhere it bounces as
    // before; a performance mode without bounce still pulls, with nothing moving.
    Binding {
        target: root.flickable
        property: "boundsMovement"
        value: Flickable.StopAtBounds
        when: root.enabled && root.flickable.atYBeginning
    }
    Binding {
        target: root.flickable
        property: "boundsBehavior"
        value: Flickable.DragOverBounds
        when: root.enabled && root.flickable.atYBeginning
    }

    Connections {
        target: root.flickable
        function onVerticalOvershootChanged() {
            if (!root.flickable.dragging || !root.enabled || root.holding)
                return;
            if (root.flickable.verticalOvershoot >= 0 && !root.pulling)
                return;
            // The rebound after a release moves it too: only the drag itself pulls
            root.follow(-root.flickable.verticalOvershoot);
        }
        function onDraggingChanged() {
            if (!root.flickable.dragging)
                root.release();
        }
    }

    /**
     * A touchpad step from the flickable (StyledFlickable hands each one here first);
     * true when the pull took it. Scrolling on toward the top from the top pulls,
     * scrolling back undoes the pull before the content moves, and the lift lets go.
     */
    function takeTouchpad(step: real, phase: int, contentTarget: real): bool {
        if (!root.enabled || root.holding)
            return false;
        if (step !== 0) {
            const minY = root.flickable.originY - root.flickable.topMargin;
            const atTop = contentTarget <= minY + 0.5 && root.flickable.contentY <= minY + 0.5;
            if (!root.pulling) {
                if (!(atTop && step > 0))
                    return false;
            } else if (root.pulled + step * root.dragMultiplier <= 0) {
                // Pushed back past where it began: the content takes it from here
                root.pulling = false;
                root.pulled = 0;
                root.distanceFraction = 0;
                return false;
            }
            root.follow(root.pulled + step * root.dragMultiplier);
            return true;
        }
        if (phase === Qt.ScrollEnd && root.pulling) {
            root.release();
            return true;
        }
        return false;
    }

    // AOSP IndicatorBox: the container's bottom edge sits at fraction × max distance,
    // so it comes out from under the top edge (the flickable clips it).
    Rectangle {
        id: indicator
        // LoadingIndicatorTokens: 48 container, 38 active shape; primary container
        implicitWidth: 48
        implicitHeight: 48
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.distanceFraction * root.threshold - height)
        visible: root.distanceFraction > 0
        radius: Appearance.rounding.full
        color: Appearance.colors.colPrimaryContainer

        // Crossfades with the loading one on default effects, as Compose's Crossfade does.
        Canvas {
            id: pullShape

            // Built on the first pull, not with every dialog that has one
            property var morphEntry: null
            property real shapeSize: 38
            readonly property real progress: Math.min(1, root.distanceFraction)
            readonly property color shapeColor: Appearance.colors.colOnPrimaryContainer

            // LoadingIndicatorDefaults.DeterminateIndicatorPolygons: a 10-vertex circle
            // turned a twentieth to meet the soft burst's points, sized by AOSP's
            // calculateScaleFactor to fit while turning, at 38 in 48.
            function prepare(): void {
                if (pullShape.morphEntry)
                    return;
                const turn = Math.PI / 10;
                const cos = Math.cos(turn), sin = Math.sin(turn);
                const circle = RoundedPolygon.RoundedPolygon.circle(10)
                    .transformed((x, y) => ({ x: x * cos - y * sin, y: x * sin + y * cos }))
                    .normalized();
                const burst = MaterialShapes.getSoftBurst();
                let factor = 1;
                for (const polygon of [circle, burst]) {
                    const b = polygon.calculateBounds();
                    const m = polygon.calculateMaxBounds();
                    factor = Math.min(factor, Math.max((b[2] - b[0]) / (m[2] - m[0]), (b[3] - b[1]) / (m[3] - m[1])));
                }
                pullShape.shapeSize = 38 * factor;
                pullShape.morphEntry = ShapeMorphCache.entry(circle, burst);
            }

            anchors.fill: parent
            // Determinate: half a turn back over the pull, and on past the threshold
            rotation: -root.distanceFraction * 180
            opacity: root.holding ? 0 : 1
            visible: opacity > 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }

            onProgressChanged: requestPaint()
            onShapeColorChanged: requestPaint()
            // A paint asked for while hidden is dropped
            onVisibleChanged: if (visible) requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                if (pullShape.progress <= 0)
                    return;
                pullShape.prepare();
                const cubics = pullShape.morphEntry.morph.asCubics(pullShape.progress);
                const s = pullShape.shapeSize;
                ctx.fillStyle = pullShape.shapeColor;
                ctx.translate(width / 2, height / 2);
                ctx.scale(s, s);
                ctx.translate(-0.5, -0.5);
                ctx.beginPath();
                ctx.moveTo(cubics[0].anchor0X, cubics[0].anchor0Y);
                for (const c of cubics)
                    ctx.bezierCurveTo(c.control0X, c.control0Y, c.control1X, c.control1Y, c.anchor1X, c.anchor1Y);
                ctx.closePath();
                ctx.fill();
            }
        }

        MaterialLoadingIndicator {
            anchors.fill: parent
            color: "transparent"
            loading: root.holding
            opacity: root.holding ? 1 : 0
            visible: opacity > 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
        }
    }
}
