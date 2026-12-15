import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Controls

/**
 * A button with ripple effect similar to in Material Design.
 */
Button {
    id: root
    property bool toggled
    property string buttonText
    property bool pointingHandCursor: true
    property real buttonRadius: Appearance?.rounding?.small ?? 4
    // M3 Expressive presses converge on CornerSmall (8dp), but 58 buttons here rest at
    // `rounding.full` or height/2, and squaring a pill or a circle on press reads as a
    // glitch, not feedback. Opt in per widget with buttonRadiusPressed instead.
    property real buttonRadiusPressed: buttonRadius
    property real buttonEffectiveRadius: root.down ? root.buttonRadiusPressed : root.buttonRadius
    property int rippleDuration: 225 // Compose RippleAnimation radius expansion (DESIGN.md 3.2)
    property bool rippleEnabled: true
    property var downAction // When left clicking (down)
    property var releaseAction // When left clicking (release)
    property var altAction // When right clicking
    property var middleClickAction // When middle clicking

    // How far the background reaches past the button. Tiles inside a
    // ContentGroup use it to fill their card, which is wider than the tile -
    // per side, since only the outermost tile of a row touches each edge.
    property real backgroundBleed: 0
    property real backgroundBleedLeft: backgroundBleed
    property real backgroundBleedRight: backgroundBleed

    property real topLeftRadius: buttonEffectiveRadius
    property real topRightRadius: buttonEffectiveRadius
    property real bottomLeftRadius: buttonEffectiveRadius
    property real bottomRightRadius: buttonEffectiveRadius

    property color colBackground: ColorUtils.transparentize(Appearance?.colors.colLayer1Hover, 1) || "transparent"
    property color colBackgroundHover: Appearance?.colors.colLayer1Hover ?? "#E5DFED"
    // Hover is M3's 0.08 state film and pressed its 0.10 one - different tokens,
    // and this default used to make a press look exactly like a hover. Only the
    // caller knows which layer it painted, so rather than guess one, a press with
    // no pressed colour of its own drops back to the base and composites the real
    // film below; a caller that gives one still wins.
    property color colBackgroundActive: colBackgroundHover
    property color colBackgroundToggled: Appearance?.colors.colPrimary ?? "#65558F"
    property color colBackgroundToggledHover: Appearance?.colors.colPrimaryHover ?? "#77699C"
    property color colBackgroundToggledActive: colBackgroundToggledHover
    property color colRipple: Appearance?.colors.colLayer1Active ?? "#D6CEE2"
    property color colRippleToggled: Appearance?.colors.colPrimaryActive ?? "#D6CEE2"
    // The state film is the content colour of whatever the button is filled with.
    property color colStateLayer: root.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1

    readonly property bool ownPressColor: root.toggled ?
        !Qt.colorEqual(colBackgroundToggledActive, colBackgroundToggledHover) :
        !Qt.colorEqual(colBackgroundActive, colBackgroundHover)

    Behavior on buttonEffectiveRadius {
        animation: Appearance?.animation.elementMoveSmall.numberAnimation.createObject(this)
    }

    opacity: root.enabled ? 1 : 0.4
    property color buttonColor: root.toggled ?
        (root.down && root.ownPressColor ? colBackgroundToggledActive :
            root.hovered && !root.down ? colBackgroundToggledHover : colBackgroundToggled) :
        (root.down && root.ownPressColor ? colBackgroundActive :
            root.hovered && !root.down ? colBackgroundHover : colBackground)
    property color rippleColor: root.toggled ? colRippleToggled : colRipple

    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    function startRipple(x, y) {
        const stateY = buttonBackground.y;
        rippleAnim.x = x;
        rippleAnim.y = y - stateY;

        const dist = (ox,oy) => ox*ox + oy*oy
        const stateEndY = stateY + buttonBackground.height
        rippleAnim.radius = Math.sqrt(Math.max(dist(0, stateY), dist(0, stateEndY), dist(width, stateY), dist(width, stateEndY)))

        rippleFadeAnim.complete();
        rippleAnim.restart();
    }

    component RippleAnim: NumberAnimation {
        duration: rippleDuration
        easing.type: Appearance?.animation.elementMoveEnter.type
        easing.bezierCurve: Appearance?.animationCurves.standardDecel
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: root.pointingHandCursor ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: (event) => { 
            if(event.button === Qt.RightButton) {
                if (root.altAction) root.altAction(event);
                return;
            }
            if(event.button === Qt.MiddleButton) {
                if (root.middleClickAction) root.middleClickAction();
                return;
            }
            root.down = true
            if (root.downAction) root.downAction();
            if (!root.rippleEnabled) return;
            const {x,y} = event
            startRipple(x, y)
        }
        onReleased: (event) => {
            root.down = false
            if (event.button != Qt.LeftButton) return;
            if (root.releaseAction) root.releaseAction();
            root.click() // Because the MouseArea already consumed the event
            // Unguarded: a click that turns rippleEnabled off (a row that goes busy)
            // would otherwise leave the ripple it started at full opacity. With no
            // ripple running this fades an opacity that is already 0.
            rippleFadeAnim.restart();
        }
        onCanceled: (event) => {
            root.down = false
            rippleFadeAnim.restart();
        }
    }

    RippleAnim {
        id: rippleFadeAnim
        duration: 150 // Compose RippleAnimation.FadeOutDuration
        easing.type: Easing.Linear // Compose fades the ripple out linearly
        target: ripple
        property: "opacity"
        to: 0
    }

    SequentialAnimation {
        id: rippleAnim

        property real x
        property real y
        property real radius

        PropertyAction {
            target: ripple
            property: "x"
            value: rippleAnim.x
        }
        PropertyAction {
            target: ripple
            property: "y"
            value: rippleAnim.y
        }
        PropertyAction {
            target: ripple
            property: "opacity"
            value: 1
        }
        ParallelAnimation {
            RippleAnim {
                target: ripple
                properties: "implicitWidth,implicitHeight"
                from: rippleAnim.radius * 2 * 0.6
                to: rippleAnim.radius * 2
            }
        }
    }

    background: Rectangle {
        id: buttonBackground
        x: -root.backgroundBleedLeft
        width: root.width + root.backgroundBleedLeft + root.backgroundBleedRight
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        implicitHeight: 30

        color: root.buttonColor
        Behavior on color {
            animation: Appearance?.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        // The mask is only for the ripple, which is a circle that would spill past
        // the corners. The fill and the films round themselves, so the offscreen
        // pass exists only while a ripple shows -- not for every button at rest,
        // which put one in every list row built on this (DESIGN.md 8).
        layer.enabled: ripple.opacity > 0
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: buttonBackground.width
                height: buttonBackground.height
                topLeftRadius: root.topLeftRadius
                topRightRadius: root.topRightRadius
                bottomLeftRadius: root.bottomLeftRadius
                bottomRightRadius: root.bottomRightRadius
            }
        }

        // Focus is the fourth state DESIGN.md 3.1 requires and the library had
        // nowhere; press lands here too whenever the caller left it to the tokens.
        // Its own corners: the parent's mask is off unless a ripple is showing.
        StateOverlay {
            anchors.fill: parent
            topLeftRadius: buttonBackground.topLeftRadius
            topRightRadius: buttonBackground.topRightRadius
            bottomLeftRadius: buttonBackground.bottomLeftRadius
            bottomRightRadius: buttonBackground.bottomRightRadius
            focused: root.visualFocus
            press: root.down && !root.ownPressColor
            contentColor: root.colStateLayer
        }

        Item {
            id: ripple
            width: ripple.implicitWidth
            height: ripple.implicitHeight
            opacity: 0
            visible: width > 0 && height > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 75 // Compose RippleAnimation.FadeInDuration
                    easing.type: Easing.Linear
                }
            }

            RadialGradient {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: root.rippleColor }
                    GradientStop { position: 0.3; color: root.rippleColor }
                    GradientStop { position: 0.5; color: Qt.rgba(root.rippleColor.r, root.rippleColor.g, root.rippleColor.b, 0) }
                }
            }

            transform: Translate {
                x: -ripple.width / 2
                y: -ripple.height / 2
            }
        }
    }

    contentItem: StyledText {
        text: root.buttonText
    }
}
