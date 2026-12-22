import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * One option of a connected group (TASTE 10), in the editor's tonal voice:
 * the chosen one is secondary container with a filled icon, never a primary
 * fill, so Save copy stays the only loud thing on the window (TASTE 9).
 */
SelectionGroupButton {
    id: root

    property real iconRotation: 0

    Layout.fillWidth: true
    implicitHeight: 40
    colBackground: Appearance.colors.colLayer2
    colBackgroundHover: Appearance.colors.colLayer2Hover
    colBackgroundActive: Appearance.colors.colLayer2Active
    colBackgroundToggled: Appearance.colors.colSecondaryContainer
    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
    colBackgroundToggledActive: Appearance.colors.colSecondaryContainerActive

    contentItem: Item {
        implicitWidth: row.implicitWidth
        implicitHeight: row.implicitHeight

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 6

            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.buttonIcon.length > 0
                text: root.buttonIcon
                rotation: root.iconRotation
                iconSize: 20
                fill: root.toggled ? 1 : 0
                color: root.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer2
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.buttonText.length > 0
                text: root.buttonText
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.variableAxes: root.toggled ? Appearance.font.variableAxes.title : Appearance.font.variableAxes.main
                color: root.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer2
            }
        }
    }
}
