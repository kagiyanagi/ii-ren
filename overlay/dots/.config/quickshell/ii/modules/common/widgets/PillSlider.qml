pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import QtQuick.Controls

/**
 * Android's quick settings slider: a pill that fills a pill, no thumb. The fill is a
 * circle at zero (`footWidth`), where the caller puts its icon, and grows from there.
 * The Slider's handle is the round end of the fill, so the end follows the pointer.
 */
Slider {
    id: root

    property real radius: Config.options.appearance.sharpMode ? 0 : height / 2
    property real footWidth: height
    /** The real level is above what the slider can show. */
    property bool exceeded: false
    /** Levels worth a dot on the track, 0..1. */
    property list<real> markerValues: []
    readonly property color contentColor: root.exceeded ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
    property string tooltipContent: `${Math.round(root.visualPosition * 100)}%`

    implicitWidth: 160
    implicitHeight: 42
    padding: 0
    from: 0
    to: 1

    opacity: root.enabled ? 1 : 0.4
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    MouseArea {
        anchors.fill: parent
        onPressed: mouse => mouse.accepted = false
        cursorShape: root.pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    }

    // The grab holds for the whole drag, also past the track
    DragCursorArea {
        active: root.pressed
        anchors.margins: -Math.max(root.width, root.height)
    }

    background: Rectangle {
        radius: root.radius
        color: Appearance.colors.colSurfaceContainerHighest

        Rectangle {
            width: root.footWidth + (root.width - root.footWidth) * root.visualPosition
            height: parent.height
            radius: root.radius
            color: {
                if (root.exceeded)
                    return Appearance.colors.colError;
                if (root.pressed)
                    return Appearance.colors.colPrimaryActive;
                return root.hovered ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary;
            }
            Behavior on color {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
            }
        }

        Repeater {
            model: root.markerValues
            Rectangle {
                required property real modelData
                anchors.verticalCenter: parent?.verticalCenter
                x: root.footWidth / 2 + (root.width - root.footWidth) * modelData - width / 2
                width: 4
                height: 4
                radius: Appearance.rounding.full
                color: root.visualPosition >= modelData ? root.contentColor : Appearance.colors.colOnSurfaceVariant
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }
        }
    }

    handle: Item {
        x: (root.width - root.footWidth) * root.visualPosition
        implicitWidth: root.footWidth
        implicitHeight: root.height

        StateOverlay {
            anchors.fill: parent
            radius: root.radius
            contentColor: root.contentColor
            focused: root.enabled && root.visualFocus
        }

        StyledToolTip {
            extraVisibleCondition: root.pressed
            text: root.tooltipContent
            font {
                family: Appearance.font.family.numbers
                variableAxes: Appearance.font.variableAxes.numbers
            }
        }
    }
}
