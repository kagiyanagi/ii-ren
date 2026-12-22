pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

/**
 * The corner card the Fast Pair and connected cards share: legacy's layout
 * (title, status and the corner X over a device picture, one filled control
 * at the foot) on the desktop menu's surface. It grows out of its corner,
 * shrinks back faster, swipes away, dodges a sidebar on its side and takes no
 * keyboard. Children go under the picture; the X and a swipe emit dismissed().
 */
PanelWindow {
    id: root

    property bool shown: false
    property string layerNamespace: "quickshell:bluetoothCard"
    property real cardWidth: 344
    property string corner: "top_right"
    property string title: ""
    property string status: ""
    property bool statusIsError: false
    property var device: null
    default property alias content: extra.data
    readonly property bool hovered: cardHover.hovered
    signal dismissed()

    readonly property bool atTop: root.corner.startsWith("top")
    readonly property bool atRight: root.corner.endsWith("right")
    readonly property real gutter: Appearance.sizes.hyprlandGapsOut
    readonly property real padding: 20
    readonly property real contentWidth: root.cardWidth - root.padding * 2

    visible: (root.shown || body.opacity > 0) && !GlobalStates.screenLocked
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null
    color: "transparent"
    WlrLayershell.namespace: root.layerNamespace
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Reserves nothing but keeps clear of what the bar and dock reserve.
    exclusiveZone: 0

    // Full height and wide enough for both sides of a sidebar: a committed
    // layer surface does not move with its margins, so the card moves inside.
    anchors {
        left: !root.atRight
        right: root.atRight
        top: true
        bottom: true
    }
    readonly property real sidebarInset: (root.atRight ? GlobalStates.effectiveRightOpen : GlobalStates.effectiveLeftOpen) ? Appearance.sizes.sidebarWidth : 0
    implicitWidth: card.width + root.gutter + Appearance.sizes.elevationMargin + Appearance.sizes.sidebarWidth

    mask: Region {
        item: card
    }

    // The mask follows `card`, so it only holds geometry; `body` scales,
    // fades and swipes (a mask bakes the transform of what it follows).
    Item {
        id: card
        width: root.cardWidth
        height: layout.implicitHeight + root.padding * 2
        x: root.atRight ? root.width - card.width - root.gutter - root.sidebarInset : root.gutter + root.sidebarInset
        y: root.atTop ? root.gutter : root.height - card.height - root.gutter

        // Toggle-driven, so it reverses mid-flight (TASTE 5.6).
        Behavior on x {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }
        Behavior on y {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        readonly property bool cardShown: root.shown
        onCardShownChanged: {
            if (card.cardShown) {
                closeAnim.stop();
                swipe.reset();
                openAnim.restart();
            } else {
                openAnim.stop();
                closeAnim.restart();
            }
        }
        Component.onCompleted: {
            if (card.cardShown)
                openAnim.restart();
        }

        Item {
            id: body
            anchors.fill: parent
            opacity: 0
            scale: 0.8
            transformOrigin: root.atTop ? (root.atRight ? Item.TopRight : Item.TopLeft) : (root.atRight ? Item.BottomRight : Item.BottomLeft)
            transform: Translate {
                x: swipe.offset
            }

            // Open hand: off its buttons the card only drags (DESIGN 3.9).
            HoverHandler {
                id: cardHover
                cursorShape: Qt.OpenHandCursor
            }

            SwipeToDismiss {
                id: swipe
                onDismissed: root.dismissed()
            }

            StyledRectangularShadow {
                target: background
            }

            Rectangle {
                id: background
                anchors.fill: parent
                radius: Appearance.rounding.large
                color: Appearance.m3colors.m3surfaceContainer
            }

            ColumnLayout {
                id: layout
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: root.padding
                }
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: root.title
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Appearance.colors.colOnSurface
                            font {
                                family: Appearance.font.family.title
                                pixelSize: Appearance.font.pixelSize.title
                                variableAxes: Appearance.font.variableAxes.title
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: root.status
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: root.statusIsError ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant

                            Behavior on color {
                                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                            }
                        }
                    }

                    IconToolbarButton {
                        Layout.alignment: Qt.AlignTop
                        Layout.fillHeight: false
                        // Into the padding, so the glyph, not the button, lines up with the title.
                        Layout.topMargin: -8
                        Layout.rightMargin: -8
                        implicitHeight: 40
                        text: "close"
                        onClicked: root.dismissed()

                        StyledToolTip {
                            text: Translation.tr("Close")
                        }
                    }
                }

                BluetoothDeviceHero {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 16
                    device: root.device
                }

                ColumnLayout {
                    id: extra
                    Layout.fillWidth: true
                    Layout.topMargin: 16
                    spacing: 12
                }
            }
        }

        // Enter decelerating on the default spatial spec, the fade landing
        // first so the card reads while it grows.
        ParallelAnimation {
            id: openAnim
            NumberAnimation {
                target: body
                property: "scale"
                to: 1
                duration: Appearance.animation.elementMoveEnter.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }
            NumberAnimation {
                target: body
                property: "opacity"
                to: 1
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveEffects
            }
        }

        // Exit accelerating, on the fast exit spec.
        ParallelAnimation {
            id: closeAnim
            NumberAnimation {
                target: body
                property: "scale"
                to: 0.8
                duration: Appearance.animation.elementMoveExit.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedAccel
            }
            NumberAnimation {
                target: body
                property: "opacity"
                to: 0
                duration: Appearance.animation.elementMoveExit.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveEffects
            }
            onFinished: swipe.reset()
        }
    }
}
