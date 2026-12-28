import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.settings.configs.lockscreen

/** Settings → Lock screen → Background: what lies behind the clock, and in front of it. */
LockPageFrame {
    id: pageRoot
    title: Translation.tr("Lock background")

    ContentSection {
        icon: "wallpaper"
        title: Translation.tr("Wallpaper")
        ConfigSlider {
            buttonIcon: "blur_on"
            text: Translation.tr("Lock background blur")
            from: 0
            to: 50
            stepSize: 5
            value: Config.options.lock.blur.enable ? Config.options.lock.blur.radius : 0
            tooltipContent: `${Math.round(value)} px`
            badgeText: tooltipContent
            onMoved: {
                Config.options.lock.blur.enable = value > 0;
                if (value > 0)
                    Config.options.lock.blur.radius = value;
            }
        }
        ConfigSlider {
            buttonIcon: "brightness_low"
            text: Translation.tr("Lock background dim")
            from: 0
            to: 0.9
            stepSize: 0.02
            value: Config.options.lock.dim
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: Config.options.lock.dim = Math.round(value * 100) / 100
        }
    }

    ContentSection {
        icon: "album"
        title: Translation.tr("Album cover")
        ConfigSwitch {
            buttonIcon: "album"
            text: Translation.tr("Album cover as the lock background")
            checked: Config.options.lock.albumArt.enable
            onCheckedChanged: Config.options.lock.albumArt.enable = checked
            StyledToolTip {
                text: Translation.tr("While music is open, its cover takes the wallpaper's place.")
            }
        }
        ContentSubsection {
            visible: Config.options.lock.albumArt.enable
            title: Translation.tr("Cover filter")
            icon: "filter"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: Config.options.lock.albumArt.filter
                onSelected: value => Config.options.lock.albumArt.filter = value
                options: [
                    { displayName: Translation.tr("None"), value: "none" },
                    { displayName: Translation.tr("Grayscale"), icon: "filter_b_and_w", value: "grayscale" },
                    { displayName: Translation.tr("Tinted"), icon: "format_color_fill", value: "tint" },
                    { displayName: Translation.tr("Darker"), icon: "brightness_low", value: "dark" }
                ]
            }
        }
        ConfigSlider {
            visible: Config.options.lock.albumArt.enable
            buttonIcon: "blur_on"
            text: Translation.tr("Cover blur")
            from: 0
            to: 1
            stepSize: 0.05
            value: Config.options.lock.albumArt.blur
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: Config.options.lock.albumArt.blur = Math.round(value * 100) / 100
        }
    }

    ContentSection {
        icon: "graphic_eq"
        title: Translation.tr("Music bars")
        ConfigSwitch {
            buttonIcon: "graphic_eq"
            text: Translation.tr("Music bars on the lock screen")
            checked: Config.options.lock.visualizer.enable
            onCheckedChanged: Config.options.lock.visualizer.enable = checked
            StyledToolTip {
                text: Translation.tr("They move along the bottom while music plays, and rest when it stops.")
            }
        }
        ContentSubsection {
            visible: Config.options.lock.visualizer.enable
            title: Translation.tr("Bar shape")
            icon: "equalizer"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: Config.options.lock.visualizer.shape
                onSelected: value => Config.options.lock.visualizer.shape = value
                options: [
                    { displayName: Translation.tr("Bars"), icon: "bar_chart", value: "bars" },
                    { displayName: Translation.tr("From the middle"), icon: "align_horizontal_center", value: "mirror" },
                    { displayName: Translation.tr("Dots"), icon: "more_horiz", value: "dots" }
                ]
            }
        }
        ContentSubsection {
            visible: Config.options.lock.visualizer.enable
            title: Translation.tr("Bar colors")
            icon: "palette"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: Config.options.lock.visualizer.colorMode
                onSelected: value => Config.options.lock.visualizer.colorMode = value
                options: [
                    { displayName: Translation.tr("One color"), value: "solid" },
                    { displayName: Translation.tr("Gradient"), value: "gradient" },
                    { displayName: Translation.tr("Lava lamp"), value: "lava" },
                    { displayName: Translation.tr("Rainbow"), value: "spectrum" }
                ]
            }
            LockColorRow {
                visible: Config.options.lock.visualizer.colorMode !== "spectrum"
                label: Translation.tr("Color")
                value: Config.options.lock.visualizer.color
                onPicked: value => Config.options.lock.visualizer.color = value
            }
            LockColorRow {
                visible: Config.options.lock.visualizer.colorMode === "gradient" || Config.options.lock.visualizer.colorMode === "lava"
                label: Translation.tr("Second color")
                value: Config.options.lock.visualizer.colorEnd
                onPicked: value => Config.options.lock.visualizer.colorEnd = value
            }
        }
        ConfigSlider {
            visible: Config.options.lock.visualizer.enable && Config.options.lock.visualizer.colorMode === "lava"
            buttonIcon: "speed"
            text: Translation.tr("Lava lamp round")
            from: 5
            to: 60
            stepSize: 5
            value: Config.options.lock.visualizer.lavaSpeed
            tooltipContent: Translation.tr("%1 s").arg(Math.round(value))
            badgeText: tooltipContent
            onMoved: Config.options.lock.visualizer.lavaSpeed = Math.round(value)
        }
        ConfigSlider {
            visible: Config.options.lock.visualizer.enable
            buttonIcon: "height"
            text: Translation.tr("Bar height")
            from: 60
            to: 600
            stepSize: 20
            value: Config.options.lock.visualizer.height
            tooltipContent: `${Math.round(value)} px`
            badgeText: tooltipContent
            onMoved: Config.options.lock.visualizer.height = Math.round(value)
        }
        ConfigSlider {
            visible: Config.options.lock.visualizer.enable
            buttonIcon: "width"
            text: Translation.tr("Bar thickness")
            from: 2
            to: 48
            stepSize: 2
            value: Config.options.lock.visualizer.thickness
            tooltipContent: `${Math.round(value)} px`
            badgeText: tooltipContent
            onMoved: Config.options.lock.visualizer.thickness = Math.round(value)
        }
        ConfigSlider {
            visible: Config.options.lock.visualizer.enable
            buttonIcon: "space_bar"
            text: Translation.tr("Bar gap")
            from: 0
            to: 32
            stepSize: 2
            value: Config.options.lock.visualizer.gap
            tooltipContent: `${Math.round(value)} px`
            badgeText: tooltipContent
            onMoved: Config.options.lock.visualizer.gap = Math.round(value)
        }
        ConfigSlider {
            visible: Config.options.lock.visualizer.enable
            buttonIcon: "hearing"
            text: Translation.tr("Bar sensitivity")
            from: 20
            to: 300
            stepSize: 10
            value: Config.options.lock.visualizer.sensitivity
            tooltipContent: `${Math.round(value)}%`
            badgeText: tooltipContent
            onMoved: Config.options.lock.visualizer.sensitivity = Math.round(value)
        }
        ConfigSlider {
            visible: Config.options.lock.visualizer.enable
            buttonIcon: "airwave"
            text: Translation.tr("Bar smoothness")
            from: 0
            to: 100
            stepSize: 5
            value: Config.options.lock.visualizer.smoothness
            tooltipContent: `${Math.round(value)}%`
            badgeText: tooltipContent
            onMoved: Config.options.lock.visualizer.smoothness = Math.round(value)
        }
        ConfigSlider {
            visible: Config.options.lock.visualizer.enable
            buttonIcon: "opacity"
            text: Translation.tr("Bar opacity")
            from: 0.1
            to: 1
            stepSize: 0.05
            value: Config.options.lock.visualizer.opacity
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: Config.options.lock.visualizer.opacity = Math.round(value * 100) / 100
        }
        ConfigSwitch {
            visible: Config.options.lock.visualizer.enable
            buttonIcon: "battery_saver"
            text: Translation.tr("Fewer frames, for the battery")
            checked: Config.options.lock.visualizer.framerate === 30
            onCheckedChanged: Config.options.lock.visualizer.framerate = checked ? 30 : 60
        }
    }

    ContentSection {
        icon: "layers"
        title: Translation.tr("Depth")
        ConfigSwitch {
            buttonIcon: "layers"
            text: Translation.tr("Wallpaper subject in front of the lock clock")
            checked: Config.options.lock.depth.enable
            onCheckedChanged: Config.options.lock.depth.enable = checked
            StyledToolTip {
                text: Translation.tr("The clock stands behind the person or thing in the picture.")
            }
        }
        LockDepthRow {
            visible: Config.options.lock.depth.enable
        }
        ConfigSlider {
            visible: Config.options.lock.depth.enable
            buttonIcon: "opacity"
            text: Translation.tr("Subject opacity")
            from: 0.1
            to: 1
            stepSize: 0.05
            value: Config.options.lock.depth.opacity
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: Config.options.lock.depth.opacity = Math.round(value * 100) / 100
        }
    }
}
