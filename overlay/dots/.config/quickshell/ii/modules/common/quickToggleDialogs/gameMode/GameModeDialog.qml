pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * Game mode's page: the switch, what it is doing now, and each thing it does for a game
 * under what that thing is about. The service applies a change at once, in a running
 * game too, so there is nothing to save.
 */
WindowDialog {
    id: root
    backgroundWidth: 380
    backgroundHeight: 600

    readonly property var options: Config.options.gameMode

    Component.onCompleted: GameMode.readLimits()

    readonly property var effects: [
        { id: "animations", icon: "animation", name: Translation.tr("Animations") },
        { id: "blur", icon: "blur_on", name: Translation.tr("Blur") },
        { id: "shadows", icon: "ev_shadow", name: Translation.tr("Shadows") },
        { id: "gaps", icon: "margin", name: Translation.tr("Gaps") },
        { id: "rounding", icon: "rounded_corner", name: Translation.tr("Round corners") },
        { id: "transparency", icon: "opacity", name: Translation.tr("Transparency") }
    ]

    // One per app that is open, the game and its launcher left out.
    readonly property var openApps: {
        DesktopEntries.applications.values; // named again when the database reloads
        const seen = {};
        const apps = [];
        for (const win of HyprlandData.windowList) {
            const cls = win["class"] || win.initialClass || "";
            if (cls === "" || seen[cls.toLowerCase()] || GameDetector.classify(win) !== "" || GameMode.isLauncher(win))
                continue;
            seen[cls.toLowerCase()] = true;
            const name = DesktopEntries.heuristicLookup(cls)?.name || cls;
            apps.push({ id: cls, name: name.length > 24 ? name.slice(0, 23).trim() + "…" : name });
        }
        return apps.sort((a, b) => a.name.localeCompare(b.name));
    }

    // `list` with `one` in it if it was not, without it if it was; class names differ in case.
    function flipped(list, one: string): var {
        const rest = Array.from(list).filter(have => have.toLowerCase() !== one.toLowerCase());
        return rest.length < list.length ? rest : rest.concat([one]);
    }

    component Label: StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        font.pixelSize: Appearance.font.pixelSize.normal
        font.bold: true
        color: Appearance.colors.colSubtext
        elide: Text.ElideRight
    }

    component Section: ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
    }

    // One run of corners, so nothing but switches goes in it. Not called a row of any
    // kind: GroupPosition's users read the direction off the parent's type name.
    component Run: ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
    }

    component Option: ConfigSwitch {
        id: option
        property bool on: false
        signal flipped(bool on)
        iconSize: Appearance.font.pixelSize.larger
        checked: option.on
        onCheckedChanged: {
            if (option.checked !== option.on)
                option.flipped(option.checked);
        }
        onOnChanged: option.checked = option.on
    }

    // Filter chips: the check takes the icon's place, so a chip keeps its width.
    component Chips: Flow {
        id: chips
        property var model
        property var picked: []
        signal tapped(string id)
        property int clickIndex: -1
        Layout.fillWidth: true
        spacing: 4

        Repeater {
            model: ScriptModel {
                values: chips.model
                objectProp: "id"
            }
            delegate: SelectionGroupButton {
                required property var modelData
                readonly property bool kept: Array.from(chips.picked).some(one => one.toLowerCase() === modelData.id.toLowerCase())
                leftmost: true
                rightmost: true
                // Disabled, the button drops the selected fill but not the text colour made for it
                toggled: kept && enabled
                buttonIcon: kept ? "check" : modelData.icon ?? "add"
                buttonText: modelData.name
                onClicked: chips.tapped(modelData.id)
            }
        }
    }

    component Note: StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
        wrapMode: Text.Wrap
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 8

        StyledText {
            Layout.fillWidth: true
            text: Translation.tr("Game mode")
            font.pixelSize: Appearance.font.pixelSize.larger
            font.weight: Font.Bold
            color: Appearance.colors.colOnLayer1
            elide: Text.ElideRight
        }

        StyledSwitch {
            checkable: false
            checked: GameMode.on
            onClicked: GameMode.toggle()
        }
    }

    // Comfort View's status row: the game it has, and what it holds back for it.
    Rectangle {
        id: statusRow
        Layout.fillWidth: true
        implicitHeight: 56
        radius: Math.min(Appearance.rounding.full, height / 2)
        color: GameMode.on ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
        readonly property color contentColor: GameMode.on ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 20
            spacing: 12

            MaterialSymbol {
                text: "gamepad"
                iconSize: Appearance.font.pixelSize.hugeass
                fill: GameMode.on ? 1 : 0
                color: statusRow.contentColor
            }

            StyledText {
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.large
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: statusRow.contentColor
                text: GameMode.gameName !== "" ? GameMode.gameName
                    : GameMode.on ? Translation.tr("On, no game is open")
                    : root.options.autoStart ? Translation.tr("Turns on with the next game")
                    : Translation.tr("Off")
            }

            StyledText {
                visible: GameMode.heldApps > 0
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: statusRow.contentColor
                text: GameMode.heldApps === 1 ? Translation.tr("1 app held back")
                    : Translation.tr("%1 apps held back").arg(GameMode.heldApps)
            }
        }
    }

    StyledFlickable {
        id: flick
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: body.implicitHeight
        clip: true

        ColumnLayout {
            id: body
            width: flick.width
            spacing: 16

            Option {
                buttonIcon: "auto_mode"
                text: Translation.tr("Turn on with a game")
                description: Translation.tr("And off again when it ends")
                on: root.options.autoStart
                onFlipped: on => root.options.autoStart = on
            }

            Section {
                Label {
                    text: Translation.tr("Screen")
                }

                Run {
                    Option {
                        buttonIcon: "fit_screen"
                        text: Translation.tr("Clear the screen")
                        description: Translation.tr("The dock and screen corners make way for a fullscreen game")
                        on: root.options.clearScreen
                        onFlipped: on => root.options.clearScreen = on
                    }

                    Option {
                        enabled: root.options.clearScreen
                        buttonIcon: "bolt"
                        text: Translation.tr("Straight to the screen")
                        description: Translation.tr("Less work for the graphics, but caps the game at the screen's refresh rate")
                        on: root.options.directScanout
                        onFlipped: on => root.options.directScanout = on
                    }
                }

                Note {
                    Layout.topMargin: 4
                    text: Translation.tr("Turn off while playing")
                }

                Chips {
                    model: root.effects
                    picked: root.options.effectsOff
                    onTapped: id => root.options.effectsOff = root.flipped(root.options.effectsOff, id)
                }
            }

            Section {
                Label {
                    text: Translation.tr("Processor")
                }

                Run {
                    Option {
                        buttonIcon: "speed"
                        text: Translation.tr("Game first")
                        description: GameMode.helperError === "unsupported" ? Translation.tr("This system can't put a game first")
                            : GameMode.helperError === "failed" ? Translation.tr("Stopped working, turn game mode off and on")
                            : Translation.tr("Other apps get the time the game leaves, until you switch to them")
                        on: root.options.gameFirst
                        onFlipped: on => root.options.gameFirst = on
                    }

                    Option {
                        buttonIcon: "rocket_launch"
                        text: Translation.tr("Slow the launcher down")
                        description: Translation.tr("Once the game has been open for a minute")
                        on: root.options.restLauncher
                        onFlipped: on => root.options.restLauncher = on
                    }
                }

                Note {
                    Layout.topMargin: 4
                    visible: root.openApps.length > 0
                    opacity: root.options.gameFirst ? 1 : 0.4
                    text: Translation.tr("Never held back")
                }

                Chips {
                    visible: root.openApps.length > 0
                    enabled: root.options.gameFirst
                    opacity: root.options.gameFirst ? 1 : 0.4
                    model: root.openApps
                    picked: root.options.keepApps
                    onTapped: id => root.options.keepApps = root.flipped(root.options.keepApps, id)
                }
            }

            Section {
                visible: GameMode.canLimit

                Label {
                    text: Translation.tr("Frame limit")
                }

                RowLayout {
                    id: limits
                    readonly property var steps: [0, 30, 60, 120]
                    Layout.fillWidth: true
                    uniformCellSizes: true
                    spacing: 4

                    Repeater {
                        model: limits.steps
                        delegate: SelectionGroupButton {
                            id: step
                            required property int index
                            required property int modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 40
                            leftmost: index === 0
                            rightmost: index === limits.steps.length - 1
                            buttonText: modelData === 0 ? Translation.tr("Off") : modelData
                            toggled: root.options.fpsLimit === modelData
                            onClicked: root.options.fpsLimit = modelData

                            // Centred: the button's own row leaves a short label at its start
                            contentItem: StyledText {
                                text: step.buttonText
                                horizontalAlignment: Text.AlignHCenter
                                color: step.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
                            }
                        }
                    }
                }

                Note {
                    text: Translation.tr("For games that run with MangoHud")
                }
            }

            Section {
                Label {
                    text: Translation.tr("Interruptions")
                }

                Run {
                    Option {
                        buttonIcon: "do_not_disturb_on"
                        text: Translation.tr("Do not disturb")
                        on: root.options.dnd
                        onFlipped: on => root.options.dnd = on
                    }

                    Option {
                        buttonIcon: "coffee"
                        text: Translation.tr("Keep the screen on")
                        description: Translation.tr("While a game is fullscreen")
                        on: root.options.keepAwake
                        onFlipped: on => root.options.keepAwake = on
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 4

        Item {
            Layout.fillWidth: true
        }

        RippleButton {
            id: doneButton
            buttonRadius: Appearance.rounding.full
            colBackground: Appearance.colors.colPrimary
            colBackgroundHover: Appearance.colors.colPrimaryHover
            colRipple: Appearance.colors.colPrimaryActive
            implicitHeight: 36
            implicitWidth: doneText.implicitWidth + 48
            onClicked: root.dismiss()

            contentItem: StyledText {
                id: doneText
                text: Translation.tr("Done")
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                font.pixelSize: Appearance.font.pixelSize.small
                font.variableAxes: ({
                        "wght": 700
                    })
                color: Appearance.colors.colOnPrimary
            }
        }
    }
}
