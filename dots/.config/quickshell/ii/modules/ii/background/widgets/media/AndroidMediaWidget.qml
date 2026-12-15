pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.models
import qs.modules.ii.background.widgets

AbstractBackgroundWidget {
    id: root

    configEntryName: "media"

    implicitWidth: contentItem.implicitWidth
    implicitHeight: contentItem.implicitHeight

    property bool showShadow: true

    MediaPlaybackState {
        id: playback
        albumColors: Config.options.background.widgets.media.dynamicAlbumColors
        ticking: root.visible
    }

    readonly property bool playing: playback.isPlaying
    readonly property string trackTitle: StringUtils.cleanMusicTitle(playback.title) || Translation.tr("No media")
    readonly property string trackArtist: playback.artist || Translation.tr("Unknown artist")
    readonly property bool hasTrack: playback.hasTrack
    readonly property string artSource: playback.artSource

    property real artVignetteBlur: root.playing ? 50 : 90

    readonly property bool useDynamicColors: Config.options.background.widgets.media.dynamicAlbumColors && root.artSource !== ""
    readonly property AdaptedMaterialScheme blendedColors: playback.albumScheme

    // ── Widget color scheme (used when album art colors are off or no media) ──
    readonly property color cardBgColor: useDynamicColors ? root.blendedColors.colPrimaryContainer : WidgetColorScheme.cardBgColor
    readonly property color textColorOnBg: useDynamicColors ? root.blendedColors.colOnPrimaryContainer : WidgetColorScheme.textColorOnBg
    readonly property color subtextColorOnBg: useDynamicColors ? ColorUtils.transparentize(root.blendedColors.colOnPrimaryContainer, 0.35) : WidgetColorScheme.subtextColorOnBg
    readonly property color accentColor: useDynamicColors ? root.blendedColors.colPrimary : WidgetColorScheme.accentColor
    readonly property color pillFillColor: useDynamicColors ? root.blendedColors.colPrimaryContainer : WidgetColorScheme.pillFillColor
    readonly property color pillFillColorHover: useDynamicColors ? root.blendedColors.colPrimaryContainerHover : ColorUtils.mix(WidgetColorScheme.pillFillColor, WidgetColorScheme.accentColor, 0.15)
    readonly property color pillFillColorActive: useDynamicColors ? root.blendedColors.colPrimaryContainerActive : ColorUtils.mix(WidgetColorScheme.pillFillColor, WidgetColorScheme.accentColor, 0.25)
    readonly property color onPillFillColor: useDynamicColors ? root.blendedColors.colOnPrimaryContainer : WidgetColorScheme.textColorOnPillFill

    readonly property color artTextColor: root.textColorOnBg
    readonly property color artSubtextColor: root.subtextColorOnBg

    Behavior on artVignetteBlur {
        NumberAnimation {
            duration: 500 // MotionTokens.kt DurationLong2
            easing.type: Easing.OutCubic
        }
    }

    readonly property string displaySongText: {
        if (LyricsService.hasSyncedLines && LyricsService.statusText !== "") {
            return LyricsService.statusText;
        }
        return root.trackTitle;
    }

    Component.onCompleted: LyricsService.initiliazeLyrics()

    Item {
        id: contentItem

        implicitWidth: 480
        implicitHeight: 240

        // The loaded shadow's parent is the Loader, from which mainBg is out of
        // anchors' reach: the Loader takes the target's place and the shadow fills it.
        Loader {
            active: root.showShadow
            anchors.fill: mainBg
            sourceComponent: StyledRectangularShadow {
                target: mainBg
                anchors.fill: undefined
            }
        }

        Rectangle {
            id: mainBg
            anchors.fill: parent
            color: root.cardBgColor
            radius: Appearance.rounding.windowRounding + 16
            clip: true

            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: mainBg.width
                    height: mainBg.height
                    radius: mainBg.radius
                }
            }

            Item {
                anchors.fill: parent
                visible: root.hasTrack

                Image {
                    id: artBlurredUnderlay
                    anchors.fill: parent
                    source: root.artSource
                    fillMode: Image.PreserveAspectCrop
                    visible: root.artSource !== ""
                    layer.enabled: root.artVignetteBlur > 0
                    layer.effect: MultiEffect {
                        blurEnabled: root.artVignetteBlur > 0
                        blurMax: 128
                        blur: root.artVignetteBlur / 128
                    }
                }

                Item {
                    id: vignetteMask
                    anchors.fill: parent

                    RadialGradient {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 1) }
                            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0) }
                        }
                        horizontalRadius: width * 0.65
                        verticalRadius: height * 0.65
                    }
                }

                Item {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: OpacityMask {
                        maskSource: vignetteMask
                    }

                    Image {
                        id: artExpanded
                        anchors.fill: parent
                        source: root.artSource
                        fillMode: Image.PreserveAspectCrop
                        opacity: 0.85
                        visible: root.artSource !== ""
                    }
                }
            }

            Item {
                anchors.fill: parent
                visible: root.hasTrack
                opacity: root.playing ? 0.55 : 0.75

                Behavior on opacity {
                    NumberAnimation {
                        duration: 400 // MotionTokens.kt DurationMedium4
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                        GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.05) }
                        GradientStop { position: 0.8; color: Qt.rgba(0, 0, 0, 0.25) }
                        GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.45) }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.3)
                    opacity: root.playing ? 0.0 : 0.5

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 500 // MotionTokens.kt DurationLong2
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            Item {
                anchors.fill: parent
                visible: root.hasTrack
                opacity: 0.3

                RadialGradient {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0) }
                        GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.9) }
                    }
                    horizontalRadius: width * 0.7
                    verticalRadius: height * 0.7
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                anchors.topMargin: 16
                anchors.bottomMargin: 16
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36

                    MaterialShape {
                        implicitWidth: 36
                        implicitHeight: 36
                        shapeString: "Cookie12Sided"
                        color: "transparent"
                        Layout.alignment: Qt.AlignLeft | Qt.AlignTop

                        Loader {
                            id: appIconLoader
                            anchors.fill: parent
                            active: playback.hasPlayer && playback.player.desktopEntry !== ""
                            sourceComponent: IconImage {
                                implicitSize: 26
                                source: Quickshell.iconPath(playback.player?.desktopEntry ?? "audio-x-generic", "audio-x-generic")
                            }
                        }

                        Loader {
                            anchors.fill: parent
                            active: !appIconLoader.active
                            visible: root.hasTrack
                            sourceComponent: MaterialSymbol {
                                anchors.centerIn: parent
                                text: "music_note"
                                iconSize: 18
                                color: root.textColorOnBg
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    RippleButton {
                        id: audioPill
                        implicitHeight: 32
                        leftPadding: 12
                        rightPadding: 12
                        Layout.alignment: Qt.AlignTop
                        colBackground: root.pillFillColor
                        colBackgroundHover: root.pillFillColorHover
                        colRipple: root.pillFillColorActive
                        buttonRadius: Appearance.rounding.full

                        readonly property string activeAudioDeviceName: Audio.sink ? (Audio.sink.description || "") : ""
                        readonly property string audioDeviceIcon: {
                            let desc = activeAudioDeviceName.toLowerCase();
                            if (desc.includes("headphone") || desc.includes("headset") || desc.includes("wired")) {
                                    return "headphones";
                            }
                            return "volume_up";
                        }

                        onClicked: {
                            GlobalStates.openRightSidebar();
                            Qt.callLater(() => {
                                GlobalStates.requestVolumeDialog = true;
                            });
                        }

                        contentItem: RowLayout {
                            id: audioPillLayout
                            spacing: 6

                            MaterialSymbol {
                                text: audioPill.audioDeviceIcon
                                iconSize: 14
                                color: root.onPillFillColor
                            }

                            StyledText {
                                text: audioPill.activeAudioDeviceName !== "" ? audioPill.activeAudioDeviceName : Translation.tr("Audio")
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.bold: true
                                color: root.onPillFillColor
                                Layout.maximumWidth: 160
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 20

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 4

                        Item {
                            id: lyricsWrapper
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: root.hasTrack
                            clip: true

                            Column {
                                id: lyricsContainer
                                width: parent.width
                                spacing: 0
                                y: lyricsContainer.baseY - lyricsContainer.rowHeight - lyricsContainer.scrollOffset
                                visible: LyricsService.hasSyncedLines

                                readonly property int rowHeight: Math.floor(parent.height / 2.5)
                                readonly property real baseY: (parent.height - rowHeight) / 2
                                readonly property int targetCurrentIndex: LyricsService.hasSyncedLines ? LyricsService.currentIndex : -1
                                property int lastIndex: -1
                                property bool isMovingForward: true
                                property real scrollOffset: 0
                                readonly property real animProgress: rowHeight > 0 ? Math.abs(scrollOffset) / rowHeight : 0

                                onTargetCurrentIndexChanged: {
                                    if (targetCurrentIndex !== lastIndex && LyricsService.hasSyncedLines) {
                                        isMovingForward = targetCurrentIndex > lastIndex;
                                        lastIndex = targetCurrentIndex;
                                        scrollAnim.stop();
                                        scrollOffset = isMovingForward ? -rowHeight : rowHeight;
                                        scrollAnim.start();
                                    }
                                }

                                NumberAnimation {
                                    id: scrollAnim
                                    target: lyricsContainer
                                    property: "scrollOffset"
                                    to: 0
                                    duration: 400 // MotionTokens.kt DurationMedium4
                                    easing.type: Easing.OutQuart
                                }

                                Repeater {
                                    model: 3

                                    Item {
                                        required property int index
                                        property int lineOffset: index - 1
                                        property int actualIndex: lyricsContainer.targetCurrentIndex + lineOffset
                                        property bool isValidLine: LyricsService.hasSyncedLines && actualIndex >= 0 && actualIndex < LyricsService.syncedLines.length

                                        width: parent.width
                                        height: lyricsContainer.rowHeight

                                        property int oldLineOffset: lyricsContainer.isMovingForward ? lineOffset + 1 : lineOffset - 1

                                        function getOpacityForOffset(offset) {
                                            let dist = Math.abs(offset);
                                            if (dist === 0) return 1.0;
                                            if (dist === 1) return 0.35;
                                            return 0.1;
                                        }
                                        property real targetOpacity: getOpacityForOffset(lineOffset)
                                        property real startOpacity: getOpacityForOffset(oldLineOffset)
                                        opacity: startOpacity + (targetOpacity - startOpacity) * (1.0 - lyricsContainer.animProgress)

                                        function getScaleForOffset(offset) {
                                            return Math.abs(offset) === 0 ? 1.0 : 0.9;
                                        }
                                        property real targetScale: getScaleForOffset(lineOffset)
                                        property real startScale: getScaleForOffset(oldLineOffset)
                                        scale: startScale + (targetScale - startScale) * (1.0 - lyricsContainer.animProgress)

                                        transformOrigin: Item.Center

                                        StyledText {
                                            anchors.fill: parent
                                            font.family: Appearance.font.family.main
                                            font.pixelSize: Appearance.font.pixelSize.huge
                                            font.weight: Math.abs(lineOffset) === 0 ? Font.Black : Font.Medium
                                            font.styleName: Math.abs(lineOffset) === 0 ? "Rounded" : "Regular"
                                            font.hintingPreference: Font.PreferNoHinting
                                            color: root.artTextColor
                                            text: isValidLine ? LyricsService.syncedLines[actualIndex].text : ""
                                            horizontalAlignment: Text.AlignLeft
                                            verticalAlignment: Text.AlignVCenter
                                            elide: Text.ElideRight
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 2
                                        }
                                    }
                                }
                            }

                            StyledText {
                                visible: !LyricsService.hasSyncedLines
                                anchors.fill: parent
                                font.family: Appearance.font.family.main
                                font.pixelSize: Appearance.font.pixelSize.hugeass
                                font.weight: Font.Black
                                font.styleName: "Rounded"
                                color: root.artTextColor
                                text: root.displaySongText
                                maximumLineCount: 3
                                wrapMode: Text.WordWrap
                                elide: Text.ElideRight
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: root.hasTrack
                            font.family: Appearance.font.family.main
                            font.pixelSize: Appearance.font.pixelSize.normal
                            color: root.artSubtextColor
                            text: root.trackArtist
                            maximumLineCount: 1
                            elide: Text.ElideRight
                        }

                        RowLayout {
                            visible: !root.hasTrack
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 16

                                MaterialShape {
                                    Layout.preferredWidth: 80
                                    Layout.preferredHeight: 80
                                    Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                                    shapeString: "Cookie9Sided"
                                    color: root.pillFillColor

                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: "graphic_eq"
                                        iconSize: 42
                                        color: root.onPillFillColor
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 4

                                    StyledText {
                                        Layout.fillWidth: true
                                        font.family: Appearance.font.family.main
                                        font.pixelSize: Appearance.font.pixelSize.huge
                                        font.weight: Font.Bold
                                        font.styleName: "Rounded"
                                        color: root.textColorOnBg
                                        text: Translation.tr("No media playing")
                                        elide: Text.ElideRight
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        font.family: Appearance.font.family.main
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        font.weight: Font.Normal
                                        color: root.subtextColorOnBg
                                        text: Translation.tr("Play music or video to start")
                                        elide: Text.ElideRight
                                        opacity: 0.85
                                    }
                                }
                        }
                    }

                    RippleButton {
                        id: playBtn
                        visible: root.hasTrack
                        implicitWidth: 64
                        implicitHeight: 64
                        buttonRadius: Appearance.rounding.large
                        colBackground: root.pillFillColor
                        colBackgroundHover: root.pillFillColorHover
                        colRipple: root.pillFillColorActive
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter

                        onClicked: root.playing ? playback.pause() : playback.play()

                        contentItem: Item {
                            implicitWidth: 64
                            implicitHeight: 64
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: root.playing ? "pause" : "play_arrow"
                                iconSize: 36
                                color: root.onPillFillColor
                                fill: 1
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    spacing: 16
                    Layout.alignment: Qt.AlignBottom

                    RippleButton {
                        id: prevBtn
                        implicitWidth: 32
                        implicitHeight: 32
                        buttonRadius: Appearance.rounding.full
                        colBackground: "transparent"
                        colBackgroundHover: "transparent"
                        colRipple: root.pillFillColor
                        colStateLayer: root.textColorOnBg

                        StateOverlay {
                            anchors.fill: parent
                            radius: prevBtn.buttonRadius
                            hover: prevBtn.hovered && !prevBtn.down
                            contentColor: root.textColorOnBg
                        }

                        onClicked: playback.previous()

                        contentItem: Item {
                            implicitWidth: 32
                            implicitHeight: 32
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "skip_previous"
                                iconSize: 20
                                fill: 1
                                color: playback.canGoPrevious ? root.textColorOnBg : root.subtextColorOnBg
                                opacity: playback.canGoPrevious ? 1.0 : 0.4
                            }
                        }
                    }

                    Item {
                        id: progressArea
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20
                        Layout.alignment: Qt.AlignVCenter

                        Loader {
                            id: sliderLoader
                            anchors.fill: parent
                            active: playback.canSeek
                            sourceComponent: StyledSlider {
                                configuration: StyledSlider.Configuration.Wavy
                                animateWave: root.playing && root.visible && !root.coveredByWindows
                                highlightColor: root.accentColor
                                trackColor: Qt.rgba(1, 1, 1, 0.2)
                                handleColor: root.accentColor
                                value: playback.progress
                                onMoved: playback.seek(value)
                            }
                        }

                        Loader {
                            id: progressBarLoader
                            anchors {
                                verticalCenter: parent.verticalCenter
                                left: parent.left
                                right: parent.right
                            }
                            active: playback.hasPlayer && !playback.canSeek
                            sourceComponent: StyledProgressBar {
                                wavy: root.playing
                                animateWave: root.playing && root.visible && !root.coveredByWindows
                                highlightColor: root.accentColor
                                trackColor: Qt.rgba(1, 1, 1, 0.2)
                                value: playback.progress
                            }
                        }
                    }

                    RippleButton {
                        id: nextBtn
                        implicitWidth: 32
                        implicitHeight: 32
                        buttonRadius: Appearance.rounding.full
                        colBackground: "transparent"
                        colBackgroundHover: "transparent"
                        colRipple: root.pillFillColor
                        colStateLayer: root.textColorOnBg

                        StateOverlay {
                            anchors.fill: parent
                            radius: nextBtn.buttonRadius
                            hover: nextBtn.hovered && !nextBtn.down
                            contentColor: root.textColorOnBg
                        }

                        onClicked: playback.next()

                        contentItem: Item {
                            implicitWidth: 32
                            implicitHeight: 32
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "skip_next"
                                iconSize: 20
                                fill: 1
                                color: playback.canGoNext ? root.textColorOnBg : root.subtextColorOnBg
                                opacity: playback.canGoNext ? 1.0 : 0.4
                            }
                        }
                    }
                }
            }
        }
    }
}
