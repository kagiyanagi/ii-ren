import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * One choice of a connected list (a mode, a microphone): what it is, what to expect of it,
 * and a check on the chosen one. `trailing` holds what else can be done with it.
 */
RippleButton {
    id: root

    property string symbol: ""
    property string title: ""
    property string summary: ""
    property string note: ""
    property bool chosen: false
    property bool first: false
    property bool last: false
    default property alias trailing: trailingRow.data
    /** In place of a symbol: a picture of its own, which a choice does not swap for a check. */
    property alias leading: leadingRow.data
    property alias below: belowColumn.data

    property color colContent: root.chosen ? ClockStyle.colOnSecondaryContainer : Appearance.colors.colOnLayer2
    readonly property real outer: Appearance.rounding.normal
    readonly property real seam: Appearance.rounding.unsharpenmore

    Layout.fillWidth: true
    padding: 0
    implicitHeight: Math.max(ClockStyle.rowHeight, column.implicitHeight + ClockStyle.gap * 2)
    topLeftRadius: root.chosen || root.down || root.first ? root.outer : root.seam
    topRightRadius: root.topLeftRadius
    bottomLeftRadius: root.chosen || root.down || root.last ? root.outer : root.seam
    bottomRightRadius: root.bottomLeftRadius
    colBackground: root.chosen ? ClockStyle.colSecondaryContainer : Appearance.colors.colLayer2
    colBackgroundHover: root.chosen ? ClockStyle.colSecondaryContainerHover : Appearance.colors.colLayer2Hover
    colRipple: root.chosen ? ClockStyle.colSecondaryContainerActive : Appearance.colors.colLayer2Active

    contentItem: Item {
        ColumnLayout {
            id: column
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: ClockStyle.gapLarge
                rightMargin: ClockStyle.gap
            }
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: ClockStyle.gapLarge

                RowLayout {
                    id: leadingRow
                    visible: children.length > 0
                }
                MaterialSymbol {
                    visible: root.symbol.length > 0
                    text: root.chosen ? "check" : root.symbol
                    iconSize: ClockStyle.iconNormal
                    color: root.colContent
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: ClockStyle.gapSmall
                        StyledText {
                            Layout.fillWidth: true
                            text: root.title
                            horizontalAlignment: Text.AlignLeft // also a title in Arabic
                            font.pixelSize: ClockStyle.textNormal
                            font.weight: root.chosen ? Font.DemiBold : Font.Medium
                            color: root.colContent
                            elide: Text.ElideRight
                        }
                        StyledText {
                            visible: root.note.length > 0
                            text: root.note
                            font.pixelSize: ClockStyle.textSmall
                            color: root.colContent
                            opacity: 0.72
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: root.summary.length > 0
                        text: root.summary
                        font.pixelSize: ClockStyle.textSmall
                        color: root.colContent
                        opacity: 0.72
                        wrapMode: Text.Wrap
                    }
                }
                RowLayout {
                    id: trailingRow
                    spacing: ClockStyle.gapTiny
                }
            }
            ColumnLayout {
                id: belowColumn
                Layout.fillWidth: true
                // Never hidden: what is in a hidden item cannot say it is visible again.
                Layout.topMargin: implicitHeight > 0 ? ClockStyle.gapSmall : 0
            }
        }
    }
}
