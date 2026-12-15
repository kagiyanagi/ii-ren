import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.models
import qs.modules.ii.background.widgets

AbstractBackgroundWidget {
    id: root

    configEntryName: "media_cd"

    readonly property real contentScale: (Config.options.background.widgets.media_cd.widgetSize ?? 100) / 100.0
    implicitWidth: 240 * contentScale
    implicitHeight: 240 * contentScale

    readonly property color cardBgColor: useDynamicColors ? blendedColors.colPrimaryContainer : WidgetColorScheme.cardBgColor
    readonly property color textColorOnBg: useDynamicColors ? blendedColors.colOnPrimaryContainer : WidgetColorScheme.textColorOnBg
    readonly property color subtextColorOnBg: useDynamicColors ? ColorUtils.transparentize(blendedColors.colOnPrimaryContainer, 0.6) : WidgetColorScheme.subtextColorOnBg
    readonly property color accentColor: useDynamicColors ? blendedColors.colPrimary : WidgetColorScheme.accentColor

    readonly property bool albumColorsEnabled: Config.options.background.widgets.media_cd.dynamicAlbumColors ?? false
    readonly property bool useDynamicColors: root.albumColorsEnabled && playback.artSource !== ""
    readonly property AdaptedMaterialScheme blendedColors: playback.albumScheme

    MediaPlaybackState {
        id: playback
        albumColors: root.albumColorsEnabled
        ticking: true
    }

    readonly property string songTitle: playback.title || Translation.tr("Unknown title")
    readonly property string artistName: playback.artist || Translation.tr("Unknown artist")

    // With no player the card shows placeholder times rather than 0:00 / 0:00.
    readonly property real position: playback.hasPlayer ? playback.position : 163
    readonly property real length: playback.hasPlayer ? playback.length : 258
    readonly property real progress: playback.length > 0 ? playback.progress : 0.63

    StyledRectangularShadow {
        id: bgShadow
        target: bgRect
        visible: Config.options.background.widgets.media_cd.enableShadows ?? true
    }

    // Main Card background
    Rectangle {
        id: bgRect
        anchors.fill: parent
        color: root.cardBgColor
        radius: Appearance.rounding.windowRounding
        clip: true

        layer.enabled: Config.options.background.widgets.media_cd.enableInnerShadow ?? true
        layer.effect: InnerShadow {
            color: Qt.rgba(0, 0, 0, 0.15)
            radius: 8.0 // design-ok: the shadow's blur, not a corner
            samples: 16
            horizontalOffset: 0
            verticalOffset: 1
            spread: 0.0
        }

        Item {
            anchors.fill: parent

            // 1. Album Art Circle Container (Anchored to top, height: 100)
            Item {
                id: topCircleContainer
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: 176
                height: 100
                clip: true

                // Drop shadow for album art
                DropShadow {
                    anchors.fill: circleMaskArea
                    source: circleMaskArea
                    radius: 20 // design-ok: the shadow's blur, not a corner
                    samples: 24
                    color: Qt.rgba(0, 0, 0, 0.18)
                    verticalOffset: 4
                    horizontalOffset: 0
                }

                Item {
                    id: circleMaskArea
                    width: 176
                    height: 176
                    anchors.top: parent.top
                    anchors.topMargin: -86 // Exposes bottom 100px arc inside topCircleContainer
                    anchors.horizontalCenter: parent.horizontalCenter

                    Image {
                        id: coverArtImage
                        anchors.fill: parent
                        source: playback.artSource !== "" ? playback.artSource : "file://" + Directories.scriptPath + "/../assets/images/default_cover.png"
                        fillMode: Image.PreserveAspectCrop
                        visible: false
                    }

                    Rectangle {
                        id: maskCircle
                        anchors.fill: parent
                        radius: width / 2
                        color: "black"
                        visible: false
                    }

                    OpacityMask {
                        anchors.fill: parent
                        source: coverArtImage
                        maskSource: maskCircle
                    }
                }
            }

            // 2. Bottom Content Layout (Anchored strictly to topCircleContainer.bottom)
            ColumnLayout {
                anchors.top: topCircleContainer.bottom
                anchors.topMargin: 4
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 2

                // Author Name (Reduced opacity subtext)
                StyledText {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignHCenter
                    text: root.artistName
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.family: Appearance.font.family.title
                    color: root.subtextColorOnBg
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                // Song Name
                StyledText {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignHCenter
                    text: root.songTitle
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.family: Appearance.font.family.title
                    font.weight: Font.DemiBold
                    color: root.textColorOnBg
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Item { Layout.preferredHeight: 2 }

                // Line Progress Slider
                Item {
                    id: progressTrack
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 60
                    implicitHeight: 3

                    Rectangle {
                        anchors.fill: parent
                        color: Qt.rgba(root.subtextColorOnBg.r, root.subtextColorOnBg.g, root.subtextColorOnBg.b, 0.2)
                        radius: height / 2
                    }

                    Rectangle {
                        height: parent.height
                        width: parent.width * root.progress
                        color: root.accentColor
                        radius: height / 2
                    }
                }

                Item { Layout.preferredHeight: 2 }

                // Time Display: 2:43 / 4:18 (Current time bold, Total time reduced opacity)
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 4

                    StyledText {
                        text: StringUtils.friendlyTimeForSeconds(root.position)
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.Bold
                        color: root.textColorOnBg
                    }

                    StyledText {
                        text: "/"
                        font.pixelSize: Appearance.font.pixelSize.normal
                        color: root.subtextColorOnBg
                    }

                    StyledText {
                        text: StringUtils.friendlyTimeForSeconds(root.length)
                        font.pixelSize: Appearance.font.pixelSize.normal
                        color: root.subtextColorOnBg
                    }
                }
            }
        }
    }
}
