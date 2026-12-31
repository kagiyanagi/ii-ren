import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.settings.configs.lockscreen

/** Settings → Lock screen → Clock. Search clones the rows: they name nothing of this page. */
LockPageFrame {
    id: pageRoot
    title: !LockTarget.login ? Translation.tr("Lock clock") : Translation.tr("Login clock")
    stage: Component {
        LockClockStage {}
    }

    ContentSection {
        icon: "schedule"
        title: Translation.tr("Style")

        ConfigSwitch {
            buttonIcon: "schedule"
            text: Translation.tr("Show the clock")
            checked: LockTarget.lock.clock.show
            onCheckedChanged: LockTarget.lock.clock.show = checked
        }
        ContentSubsection {
            title: Translation.tr("Clocks")
            icon: "grid_view"
            Layout.fillWidth: true
            LockClockGallery {}
        }
        ContentSubsection {
            id: desktopClocks
            // They come with the desktop, which a login screen is before.
            visible: !LockTarget.login
            title: Translation.tr("Desktop clocks")
            icon: "desktop_windows"
            Layout.fillWidth: true
            collapsible: true
            expanded: false
            Loader {
                Layout.fillWidth: true
                active: desktopClocks.expanded
                visible: active
                sourceComponent: LockClockGallery {
                    desktop: true
                }
            }
        }
    }

    ContentSection {
        visible: LockTarget.lock.clock.show && !LockTarget.lock.clock.style.startsWith("widget:")
        icon: "touch_app"
        title: Translation.tr("Parts")
        LockPartPanel {
            stage: pageRoot.stageItem
        }
    }

    ContentSection {
        icon: "text_fields"
        title: Translation.tr("Letters")

        ContentSubsection {
            title: Translation.tr("Clock font")
            icon: "font_download"
            Layout.fillWidth: true
            LockFontRow {
                value: LockTarget.lock.clock.font
                onPicked: family => LockTarget.lock.clock.font = family
            }
        }
        ConfigSlider {
            buttonIcon: "format_bold"
            text: Translation.tr("Clock weight")
            from: 0
            to: 1000
            stepSize: 50
            value: LockTarget.lock.clock.weight
            tooltipContent: value < 1 ? Translation.tr("Automatic") : `${Math.round(value)}`
            badgeText: tooltipContent
            onMoved: LockTarget.lock.clock.weight = Math.round(value)
        }
        // Only the shell's own font has these two.
        ConfigSlider {
            buttonIcon: "width"
            text: Translation.tr("Clock letter width")
            visible: LockTarget.lock.clock.font === "" || LockTarget.lock.clock.font === "Google Sans Flex"
            from: 20
            to: 150
            stepSize: 5
            value: LockTarget.lock.clock.width || 20
            tooltipContent: value < 25 ? Translation.tr("Automatic") : `${Math.round(value)}%`
            badgeText: tooltipContent
            onMoved: LockTarget.lock.clock.width = value < 25 ? 0 : Math.round(value)
        }
        ConfigSlider {
            buttonIcon: "rounded_corner"
            text: Translation.tr("Clock letter roundness")
            visible: LockTarget.lock.clock.font === "" || LockTarget.lock.clock.font === "Google Sans Flex"
            from: -10
            to: 100
            stepSize: 10
            value: LockTarget.lock.clock.roundness < 0 ? -10 : LockTarget.lock.clock.roundness
            tooltipContent: value < 0 ? Translation.tr("Automatic") : `${Math.round(value)}%`
            badgeText: tooltipContent
            onMoved: LockTarget.lock.clock.roundness = value < 0 ? -1 : Math.round(value)
        }
        ConfigSlider {
            buttonIcon: "format_letter_spacing"
            text: Translation.tr("Clock letter spacing")
            from: -0.1
            to: 0.3
            stepSize: 0.01
            value: LockTarget.lock.clock.spacing
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: LockTarget.lock.clock.spacing = Math.round(value * 100) / 100
        }
        ConfigSlider {
            buttonIcon: "format_size"
            text: Translation.tr("Clock size")
            from: 0.4
            to: 2.5
            stepSize: 0.05
            value: LockTarget.lock.clock.size
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: LockTarget.lock.clock.size = Math.round(value * 100) / 100
        }
        ConfigSlider {
            buttonIcon: "format_line_spacing"
            text: Translation.tr("Clock line spacing")
            from: 0.6
            to: 1.6
            stepSize: 0.05
            value: LockTarget.lock.clock.lineHeight
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: LockTarget.lock.clock.lineHeight = Math.round(value * 100) / 100
        }
    }

    ContentSection {
        icon: "palette"
        title: Translation.tr("Colors")
        ContentSubsection {
            title: Translation.tr("Clock colors")
            icon: "palette"
            Layout.fillWidth: true
            LockColorRow {
                label: Translation.tr("Main")
                value: LockTarget.lock.clock.colorMain
                onPicked: value => LockTarget.lock.clock.colorMain = value
            }
            LockColorRow {
                label: Translation.tr("Accent")
                value: LockTarget.lock.clock.colorAccent
                onPicked: value => LockTarget.lock.clock.colorAccent = value
            }
            LockColorRow {
                label: Translation.tr("Second shape")
                value: LockTarget.lock.clock.colorSoft
                onPicked: value => LockTarget.lock.clock.colorSoft = value
            }
            LockColorRow {
                label: Translation.tr("On a shape")
                value: LockTarget.lock.clock.colorInverse
                onPicked: value => LockTarget.lock.clock.colorInverse = value
            }
        }
    }

    ContentSection {
        icon: "123"
        title: Translation.tr("Time format")
        ContentSubsection {
            title: !LockTarget.login ? Translation.tr("Lock clock hours") : Translation.tr("Login clock hours")
            icon: "schedule"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: LockTarget.lock.clock.hours
                onSelected: value => LockTarget.lock.clock.hours = value
                options: [
                    { displayName: Translation.tr("As the bar"), icon: "sync", value: "auto" },
                    { displayName: Translation.tr("12 hours"), value: "12" },
                    { displayName: Translation.tr("24 hours"), value: "24" }
                ]
            }
        }
        ContentSubsection {
            title: Translation.tr("Zero before a single hour")
            icon: "exposure_zero"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: LockTarget.lock.clock.leadingZero
                onSelected: value => LockTarget.lock.clock.leadingZero = value
                options: [
                    { displayName: Translation.tr("As the bar"), icon: "sync", value: "auto" },
                    { displayName: "09:41", value: "on" },
                    { displayName: "9:41", value: "off" }
                ]
            }
        }
    }

    AppRowButton {
        Layout.topMargin: 4
        symbol: "restart_alt"
        label: Translation.tr("Back to the default clock")
        tooltip: Translation.tr("Your own clock and the fonts you added stay")
        onClicked: {
            const clock = LockTarget.lock.clock;
            Object.assign(clock, { show: true, style: "line", font: "", weight: 0, width: 0, roundness: -1, size: 1, lineHeight: 1,
                spacing: 0, hours: "auto", leadingZero: "auto", colorMain: "", colorAccent: "", colorSoft: "", colorInverse: "" });
            clock.edits = Array.from(clock.edits).filter(edit => edit.style === "custom");
        }
    }
}
