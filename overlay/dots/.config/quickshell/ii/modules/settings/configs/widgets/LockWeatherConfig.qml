import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.settings.configs.lockscreen

/** Settings → Lock screen → Date & weather. */
LockPageFrame {
    title: Translation.tr("Date & weather")

    ContentSection {
        icon: "today"
        title: Translation.tr("Date")
        ConfigSwitch {
            buttonIcon: "today"
            text: Translation.tr("Date under the clock")
            checked: Config.options.lock.clock.showDate
            onCheckedChanged: Config.options.lock.clock.showDate = checked
            StyledToolTip {
                text: Translation.tr("A clock style that shows the date itself hides this line's.")
            }
        }
        ContentSubsection {
            visible: Config.options.lock.clock.showDate
            title: Translation.tr("Lock date format")
            icon: "edit_calendar"
            Layout.fillWidth: true
            ConfigSelectionArray {
                currentValue: Config.options.lock.clock.dateFormat
                onSelected: value => Config.options.lock.clock.dateFormat = value
                options: [{ displayName: Translation.tr("Automatic"), icon: "hdr_auto", value: "" }]
                    .concat(["ddd, d MMM", "dddd", "d MMMM yyyy", "MMMM d", "dd/MM/yyyy", "yyyy-MM-dd"]
                        .map(format => ({ displayName: Qt.locale().toString(DateTime.clock.date, format), value: format })))
            }
        }
        ConfigSwitch {
            buttonIcon: "alarm"
            text: Translation.tr("Next alarm beside the date")
            checked: Config.options.lock.showAlarm ?? true
            onCheckedChanged: Config.options.lock.showAlarm = checked
        }
    }

    ContentSection {
        icon: "partly_cloudy_day"
        title: Translation.tr("Weather")
        ConfigSwitch {
            buttonIcon: "partly_cloudy_day"
            text: Translation.tr("Weather on the lock screen")
            checked: Config.options.lock.showWeather ?? true
            onCheckedChanged: Config.options.lock.showWeather = checked
        }
        ContentSubsection {
            title: Translation.tr("Weather place")
            icon: "vertical_align_center"
            Layout.fillWidth: true
            enabled: Config.options.lock.showWeather ?? true
            opacity: enabled ? 1 : 0.4
            ConfigSelectionArray {
                currentValue: Config.options.lock.weather.placement
                onSelected: value => Config.options.lock.weather.placement = value
                options: [
                    { displayName: Translation.tr("Beside the date"), icon: "view_column", value: "date" },
                    { displayName: Translation.tr("On its own line"), icon: "view_agenda", value: "own" }
                ]
            }
        }
        ContentSubsection {
            title: Translation.tr("Weather style")
            icon: "style"
            Layout.fillWidth: true
            enabled: Config.options.lock.showWeather ?? true
            opacity: enabled ? 1 : 0.4
            ConfigSelectionArray {
                currentValue: Config.options.lock.weather.style
                onSelected: value => Config.options.lock.weather.style = value
                options: [
                    { displayName: Translation.tr("Plain"), value: "plain" },
                    { displayName: Translation.tr("Tinted pill"), value: "tonal" },
                    { displayName: Translation.tr("Filled pill"), value: "filled" },
                    { displayName: Translation.tr("Gradient pill"), value: "gradient" },
                    { displayName: Translation.tr("Outlined pill"), value: "outline" },
                    { displayName: Translation.tr("Tinted box"), value: "box" },
                    { displayName: Translation.tr("Outlined box"), value: "outlineBox" },
                    { displayName: Translation.tr("As the cards"), value: "surface" }
                ]
            }
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.lock.showWeather ?? true
            opacity: enabled ? 1 : 0.4
            ConfigSwitch {
                buttonIcon: "image"
                text: Translation.tr("Weather picture")
                checked: Config.options.lock.weather.icon
                onCheckedChanged: Config.options.lock.weather.icon = checked
            }
            ConfigSwitch {
                buttonIcon: "thermostat"
                text: Translation.tr("Temperature")
                checked: Config.options.lock.weather.temperature
                onCheckedChanged: Config.options.lock.weather.temperature = checked
            }
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.lock.showWeather ?? true
            opacity: enabled ? 1 : 0.4
            ConfigSwitch {
                buttonIcon: "cloud"
                text: Translation.tr("Condition")
                checked: Config.options.lock.weather.condition
                onCheckedChanged: Config.options.lock.weather.condition = checked
            }
            ConfigSwitch {
                buttonIcon: "location_on"
                text: Translation.tr("Weather location")
                checked: Config.options.lock.weather.location
                onCheckedChanged: Config.options.lock.weather.location = checked
            }
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.lock.showWeather ?? true
            opacity: enabled ? 1 : 0.4
            ConfigSwitch {
                buttonIcon: "humidity_percentage"
                text: Translation.tr("Humidity")
                checked: Config.options.lock.weather.humidity
                onCheckedChanged: Config.options.lock.weather.humidity = checked
            }
            ConfigSwitch {
                buttonIcon: "air"
                text: Translation.tr("Wind")
                checked: Config.options.lock.weather.wind
                onCheckedChanged: Config.options.lock.weather.wind = checked
            }
        }
        ConfigSwitch {
            buttonIcon: "device_thermostat"
            text: Translation.tr("Feels-like temperature")
            enabled: Config.options.lock.showWeather ?? true
            checked: Config.options.lock.weather.feelsLike
            onCheckedChanged: Config.options.lock.weather.feelsLike = checked
        }
        ConfigSlider {
            buttonIcon: "format_size"
            text: Translation.tr("Weather size")
            enabled: Config.options.lock.showWeather ?? true
            opacity: enabled ? 1 : 0.4
            from: 0.6
            to: 2.5
            stepSize: 0.05
            value: Config.options.lock.weather.size
            tooltipContent: `${Math.round(value * 100)}%`
            badgeText: tooltipContent
            onMoved: Config.options.lock.weather.size = Math.round(value * 100) / 100
        }
        ContentSubsection {
            title: Translation.tr("Weather color")
            icon: "palette"
            Layout.fillWidth: true
            enabled: Config.options.lock.showWeather ?? true
            opacity: enabled ? 1 : 0.4
            LockColorRow {
                value: Config.options.lock.weather.color
                onPicked: value => Config.options.lock.weather.color = value
            }
        }
        ContentSubsection {
            title: Translation.tr("Weather font")
            icon: "font_download"
            Layout.fillWidth: true
            enabled: Config.options.lock.showWeather ?? true
            opacity: enabled ? 1 : 0.4
            LockFontRow {
                automatic: Translation.tr("The shell's")
                value: Config.options.lock.weather.font
                onPicked: family => Config.options.lock.weather.font = family
            }
        }
    }
}
