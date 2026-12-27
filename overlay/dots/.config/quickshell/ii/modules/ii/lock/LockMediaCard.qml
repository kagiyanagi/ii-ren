import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.modules.common
import qs.modules.common.widgets
import qs.services

/** What is playing, as a card on top of the lock screen's notifications. */
Rectangle {
    id: root

    property real zoom: 1
    readonly property bool hasArt: art.status === Image.Ready

    implicitHeight: row.implicitHeight + 24 * root.zoom
    radius: Appearance.rounding.large * root.zoom
    color: Appearance.colors.colBackgroundSurfaceContainer

    StyledRectangularShadow {
        target: root
        z: -1
    }

    RowLayout {
        id: row
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            margins: 12 * root.zoom
        }
        spacing: 12 * root.zoom

        Rectangle {
            id: artFrame
            implicitWidth: 56 * root.zoom
            implicitHeight: 56 * root.zoom
            // The card's corner less its inset, so the two run concentric.
            radius: Math.max(0, root.radius - 12 * root.zoom)
            color: Appearance.colors.colSecondaryContainer

            MaterialSymbol {
                anchors.centerIn: parent
                visible: !root.hasArt
                text: "music_note"
                fill: 1
                iconSize: Appearance.font.pixelSize.hugeass * root.zoom
                color: Appearance.colors.colOnSecondaryContainer
            }
            Image {
                id: art
                anchors.fill: parent
                visible: root.hasArt
                source: MprisController.artUrl ?? ""
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                layer.enabled: root.hasArt
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: artFrame.width
                        height: artFrame.height
                        radius: artFrame.radius
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4 * root.zoom

            StyledText {
                Layout.fillWidth: true
                text: MprisController.activeTrack?.title ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                maximumLineCount: 1
                font.pixelSize: Appearance.font.pixelSize.small * root.zoom
                font.variableAxes: Appearance.font.variableAxes.title
                color: Appearance.colors.colOnLayer2
            }
            StyledText {
                Layout.fillWidth: true
                text: MprisController.activeTrack?.artist ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                maximumLineCount: 1
                font.pixelSize: Appearance.font.pixelSize.smaller * root.zoom
                color: Appearance.colors.colSubtext
            }
        }

        MediaButton {
            visible: MprisController.canTogglePlaying
            symbol: MprisController.isPlaying ? "pause" : "play_arrow"
            colBackground: Appearance.colors.colSecondaryContainer
            colBackgroundHover: Appearance.colors.colSecondaryContainerHover
            colRipple: Appearance.colors.colSecondaryContainerActive
            colContent: Appearance.colors.colOnSecondaryContainer
            onClicked: MprisController.togglePlaying()
        }
        MediaButton {
            visible: MprisController.canGoNext
            symbol: "skip_next"
            colBackground: "transparent"
            colStateLayer: Appearance.colors.colOnLayer2
            colContent: Appearance.colors.colOnLayer2
            onClicked: MprisController.next()
        }
    }

    component MediaButton: RippleButton {
        id: button
        property string symbol
        property color colContent

        implicitWidth: 40 * root.zoom
        implicitHeight: 40 * root.zoom
        buttonRadius: Appearance.rounding.full

        contentItem: MaterialSymbol {
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: button.symbol
            fill: 1
            iconSize: Appearance.font.pixelSize.hugeass * root.zoom
            color: button.colContent
        }
    }
}
