pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

/**
 * What the expanded Android OSD adds around its main slider, as in Android's volume card:
 * a header (toggle, name of the level under the pointer, more) and one column per other
 * level. It has its final size at once; the card uncovers it. The main slider stays the
 * card's own, so the column on the screen edge is left free for it.
 */
Item {
    id: root

    property string currentIndicator: "volume"
    property bool isLeftPosition: false
    property real columnWidth: 48
    property real columnSpacing: 24
    property real sidePadding: 24
    property real headerHeight: 84
    property real trackTop: 96
    property real trackHeight: 268
    /** What the header says while no other column is pointed at. */
    property string mainName: ""
    property bool moreOpen: false

    readonly property bool volumeMode: root.currentIndicator === "volume"
    readonly property bool dragging: root.pointed?.dragging ?? false

    signal interacted
    signal moreToggled

    // The column the header names. It stays named across the gaps between columns.
    property OsdPillSlider pointed: null
    function release(): void {
        root.pointed = null;
    }

    component Level: OsdPillSlider {
        id: level
        width: root.columnWidth
        height: root.trackHeight
        onHoveredChanged: {
            if (level.hovered && !root.dragging)
                root.pointed = level;
        }
        onDraggingChanged: {
            if (level.dragging)
                root.pointed = level;
        }
        onMoved: root.interacted()
        onIconClicked: root.interacted()
    }

    component HeaderButton: RippleButton {
        id: headerButton
        property string symbol: ""
        property string hint: ""
        // Over the middle of the outermost columns
        width: 40
        height: 40
        y: root.headerHeight / 2 - height / 2
        buttonRadius: Appearance.rounding.full
        colBackground: "transparent"
        colBackgroundHover: Appearance.colors.colLayer1Hover
        colRipple: Appearance.colors.colLayer1Active
        colBackgroundToggled: Appearance.colors.colSecondaryContainer
        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
        colRippleToggled: Appearance.colors.colSecondaryContainerActive
        contentItem: MaterialSymbol {
            text: headerButton.symbol
            iconSize: 24
            fill: headerButton.toggled ? 1 : 0
            color: headerButton.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        StyledToolTip {
            text: headerButton.hint
        }
    }

    HeaderButton {
        id: leadingButton
        x: root.sidePadding + root.columnWidth / 2 - width / 2
        symbol: root.volumeMode ? "music_cast" : (Appearance.m3colors.darkmode ? "dark_mode" : "light_mode")
        toggled: root.volumeMode && SongRec.running
        hint: {
            if (root.volumeMode)
                return SongRec.running ? Translation.tr("Stop music recognition") : Translation.tr("Start music recognition");
            return Appearance.m3colors.darkmode ? Translation.tr("Light mode") : Translation.tr("Dark mode");
        }
        onClicked: {
            if (root.volumeMode)
                SongRec.toggleRunning();
            else if (Appearance.m3colors.darkmode)
                DarkModeService.disableDarkMode();
            else
                DarkModeService.enableDarkMode();
            root.interacted();
        }
    }

    StyledText {
        anchors.left: leadingButton.right
        anchors.right: trailingButton.left
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        height: root.headerHeight
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: root.pointed?.name ?? root.mainName
        font.family: Appearance.font.family.title
        font.variableAxes: Appearance.font.variableAxes.title
        font.pixelSize: Appearance.font.pixelSize.larger
        color: Appearance.colors.colOnSurface
    }

    HeaderButton {
        id: trailingButton
        x: root.width - root.sidePadding - root.columnWidth / 2 - width / 2
        symbol: root.volumeMode ? "settings" : "schedule"
        toggled: root.volumeMode ? root.moreOpen : Config.options.light.night.automatic
        hint: {
            if (root.volumeMode)
                return Translation.tr("Sound output and effects");
            return Config.options.light.night.automatic ? Translation.tr("Auto nightlight on") : Translation.tr("Auto nightlight off");
        }
        onClicked: {
            if (root.volumeMode) {
                root.moreToggled();
                return;
            }
            Config.options.light.night.automatic = !Config.options.light.night.automatic;
            root.interacted();
        }
    }

    component Levels: Row {
        readonly property real edgeOffset: root.sidePadding + root.columnWidth + root.columnSpacing
        y: root.trackTop
        x: root.isLeftPosition ? edgeOffset : root.width - edgeOffset - width
        spacing: root.columnSpacing
        layoutDirection: root.isLeftPosition ? Qt.LeftToRight : Qt.RightToLeft
    }

    // System sounds, each playing app, the microphone
    Loader {
        active: root.volumeMode
        anchors.fill: parent
        sourceComponent: Item {
            Levels {
                Level {
                    name: Translation.tr("System")
                    to: 100
                    value: Config.options.sounds.volume
                    muted: !Config.options.sounds.enable
                    materialSymbol: muted || value <= 0 ? "notifications_off" : "notifications"
                    onMoved: newValue => {
                        Config.options.sounds.volume = Math.round(newValue);
                        if (newValue > 0 && !Config.options.sounds.enable)
                            Config.options.sounds.enable = true;
                    }
                    onIconClicked: Config.options.sounds.enable = !Config.options.sounds.enable
                }

                Repeater {
                    model: ScriptModel {
                        values: [...Audio.outputAppNodes]
                    }

                    Level {
                        id: appColumn
                        required property PwNode modelData
                        readonly property PwNodeAudio audio: appColumn.modelData?.audio ?? null
                        readonly property string appIcon: {
                            const _ = TaskbarApps.iconThemeRevision;
                            const props = appColumn.modelData?.properties ?? {};
                            return [props["application.icon-name"], props["node.name"]]
                                .map(name => AppSearch.guessIcon(name ?? "")).find(icon => AppSearch.iconExists(icon)) ?? "";
                        }

                        PwObjectTracker {
                            objects: [appColumn.modelData]
                        }

                        // An app may be louder than the source it plays
                        to: 1.5
                        value: appColumn.audio?.volume ?? 0
                        valueText: `${Math.round(muted ? 0 : value * 100)}%`
                        muted: appColumn.audio?.muted ?? false
                        name: appColumn.modelData ? Audio.appNodeDisplayName(appColumn.modelData) : ""
                        iconSource: appColumn.appIcon !== "" ? Quickshell.iconPath(appColumn.appIcon, "image-missing") : ""
                        materialSymbol: "widgets"
                        onMoved: newValue => {
                            if (!appColumn.audio)
                                return;
                            appColumn.audio.volume = newValue;
                            if (appColumn.audio.muted && newValue > 0)
                                appColumn.audio.muted = false;
                        }
                        onIconClicked: {
                            if (appColumn.audio)
                                appColumn.audio.muted = !appColumn.audio.muted;
                        }
                    }
                }

                Level {
                    readonly property PwNodeAudio audio: Audio.source?.audio ?? null
                    name: Translation.tr("Microphone")
                    value: audio?.volume ?? 0
                    valueText: `${Math.round(muted ? 0 : value * 100)}%`
                    muted: audio?.muted ?? false
                    materialSymbol: muted || value <= 0 ? "mic_off" : "mic"
                    onMoved: newValue => {
                        if (!audio)
                            return;
                        audio.volume = newValue;
                        if (audio.muted && newValue > 0)
                            audio.muted = false;
                    }
                    onIconClicked: Audio.toggleMicMute()
                }
            }
        }
    }

    // The other of brightness and gamma, the night light, the keyboard
    Loader {
        active: !root.volumeMode
        anchors.fill: parent
        sourceComponent: Item {
            Levels {
                Level {
                    readonly property var monitor: Brightness.getTargetMonitor()
                    visible: root.currentIndicator === "gamma"
                    name: Translation.tr("Brightness")
                    value: monitor?.brightness ?? 0.5
                    materialSymbol: "brightness_high"
                    onMoved: newValue => monitor?.setBrightness(newValue)
                }

                Level {
                    visible: root.currentIndicator === "brightness"
                    name: Translation.tr("Gamma")
                    from: Hyprsunset.gammaLowerLimit
                    to: 100
                    value: Hyprsunset.gamma
                    valueText: `${Math.round(value)}%`
                    materialSymbol: "wb_twilight"
                    onMoved: newValue => Hyprsunset.setGamma(Math.round(newValue))
                    onIconClicked: Hyprsunset.setGamma(Hyprsunset.gamma === 100 ? Hyprsunset.gammaLowerLimit : 100)
                }

                Level {
                    name: Translation.tr("Nightlight")
                    // More is warmer; 6000K is daylight, so off
                    from: 6000
                    to: 1000
                    value: Config.options.light.night.colorTemperature
                    muted: !Hyprsunset.temperatureActive
                    valueText: Hyprsunset.temperatureActive ? `${Math.round(value)}K` : Translation.tr("Off")
                    materialSymbol: "wb_iridescent"
                    onMoved: newValue => {
                        Config.options.light.night.colorTemperature = Math.round(newValue);
                        if (Math.round(newValue) === 6000)
                            Hyprsunset.disableTemperature();
                        else
                            Hyprsunset.enableTemperature();
                    }
                    onIconClicked: Hyprsunset.toggleTemperature()
                }

                Level {
                    visible: KeyboardBacklight.available
                    name: Translation.tr("Keyboard")
                    to: 100
                    value: KeyboardBacklight.percentage
                    materialSymbol: value <= 0 ? "keyboard_off" : "keyboard"
                    onMoved: newValue => {
                        if (KeyboardBacklight.ready)
                            KeyboardBacklight.setValue(Math.round(newValue * KeyboardBacklight.maxValue / 100));
                    }
                    onIconClicked: {
                        if (KeyboardBacklight.ready)
                            KeyboardBacklight.setValue(KeyboardBacklight.currentValue > 0 ? 0 : KeyboardBacklight.maxValue);
                    }
                }
            }
        }
    }
}
