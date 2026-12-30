pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * Successive ionisation enthalpies as columns, first to last, on one linear scale, so the
 * jump where a full shell is broken into reads as a step. The data never holds more than
 * four, and each keeps its place: the first is always the first quarter.
 */
Item {
    id: root
    required property var values
    required property color accent
    property real progress: 1 // the columns grow out of the baseline on it

    readonly property int slots: 4
    readonly property real maximum: root.values.slice(0, root.slots).reduce((max, value) => Math.max(max, value), 0)
    readonly property list<string> ordinals: [
        Translation.tr("1st"), Translation.tr("2nd"), Translation.tr("3rd"), Translation.tr("4th")
    ]

    implicitHeight: 96

    Row {
        id: columns
        anchors.fill: parent
        spacing: 12
        visible: root.values.length > 0

        Repeater {
            model: root.slots
            delegate: ColumnLayout {
                id: column
                required property int index
                readonly property real value: root.values[column.index] ?? 0
                // From one element to the next a column moves to its new height.
                property real share: root.maximum > 0 ? column.value / root.maximum : 0
                Behavior on share {
                    NumberAnimation {
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
                    }
                }
                width: (columns.width - columns.spacing * (root.slots - 1)) / root.slots
                height: columns.height
                spacing: 4
                opacity: column.value > 0 ? 1 : 0

                Item { // the column's full height, so every bar shares one baseline
                    id: track
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Rectangle {
                        id: bar
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(track.width, 48)
                        // The value rides on top, so its room comes off the scale.
                        height: Math.max(width / 4, (track.height - reading.height - 4) * column.share * root.progress)
                        topLeftRadius: Appearance.rounding.verysmall
                        topRightRadius: Appearance.rounding.verysmall
                        bottomLeftRadius: Appearance.rounding.unsharpen
                        bottomRightRadius: Appearance.rounding.unsharpen
                        color: root.accent
                    }

                    StyledText {
                        id: reading
                        anchors.bottom: bar.top
                        anchors.bottomMargin: 4
                        anchors.horizontalCenter: bar.horizontalCenter
                        font.family: Appearance.font.family.numbers
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.variableAxes: Appearance.font.variableAxes.title
                        color: Appearance.colors.colOnLayer1
                        text: Math.round(column.value)
                    }
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colOnSurfaceVariant
                    text: root.ordinals[column.index]
                }
            }
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.values.length === 0
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colOnSurfaceVariant
        text: Translation.tr("Not measured")
    }
}
