pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services

/** The weather on the lock screen: the fields the user picked, bare or in one of the chips. */
Rectangle {
    id: root

    property real baseSize: 24
    property color colAutomatic: Appearance.m3colors.m3primaryFixed

    property var look: Config.options.lock
    readonly property var conf: root.look.weather
    readonly property var weather: Weather.data ?? ({})
    readonly property int textSize: Math.max(8, Math.round(root.baseSize * root.conf.size))
    readonly property string dress: root.conf.style
    readonly property bool chip: root.dress !== "plain"
    readonly property color colChosen: LockTheme.resolve(root.conf.color, root.colAutomatic)
    readonly property bool filled: root.dress === "filled" || root.dress === "gradient"
    // In a filled chip the chosen colour is the chip's, and the letters stand out from it.
    readonly property color colContent: root.filled ? LockTheme.on(root.colChosen)
        : root.dress === "surface" ? (root.conf.color === "" ? Appearance.colors.colOnSurface : root.colChosen) : root.colChosen

    readonly property var fields: {
        const w = root.weather;
        const list = [];
        if (root.conf.temperature)
            list.push({ symbol: "", text: w.temp ?? "" });
        if (root.conf.condition)
            list.push({ symbol: "", text: w.wDesc ?? "" });
        if (root.conf.feelsLike)
            list.push({ symbol: "", text: Translation.tr("Feels like %1").arg(w.tempFeelsLike ?? "") });
        if (root.conf.location)
            list.push({ symbol: "location_on", text: w.city ?? "" });
        if (root.conf.humidity)
            list.push({ symbol: "humidity_percentage", text: w.humidity ?? "" });
        if (root.conf.wind)
            list.push({ symbol: "air", text: w.wind ?? "" });
        return list.filter(field => field.text !== "");
    }

    implicitWidth: row.implicitWidth + (root.chip ? 2 * root.textSize * 0.8 : 0)
    implicitHeight: row.implicitHeight + (root.chip ? root.textSize * 0.8 : 0)
    radius: root.dress === "box" || root.dress === "outlineBox" ? Appearance.rounding.small : height / 2
    color: root.dress === "filled" ? root.colChosen
        : root.dress === "surface" ? Appearance.colors.colBackgroundSurfaceContainer
        : root.dress === "tonal" || root.dress === "box" ? ColorUtils.applyAlpha(root.colChosen, 0.18) : "transparent"
    border {
        width: root.dress === "outline" || root.dress === "outlineBox" ? Math.max(2, Math.round(root.textSize / 12)) : 0
        color: root.colChosen
    }
    gradient: root.dress === "gradient" ? sweep : null
    Gradient {
        id: sweep
        orientation: Gradient.Horizontal
        GradientStop {
            position: 0
            color: root.colChosen
        }
        GradientStop {
            position: 1
            color: Qt.darker(root.colChosen, 1.35)
        }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Math.round(root.textSize / 3)

        Image {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.conf.icon
            width: root.textSize
            height: root.textSize
            sourceSize: Qt.size(width, height)
            fillMode: Image.PreserveAspectFit
            source: root.visible && root.conf.icon ? WeatherIcons.getWeatherIcon(root.weather.wCode ?? 113, false) : ""
        }
        Repeater {
            model: root.fields
            Row {
                id: field
                required property int index
                required property var modelData
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: field.index > 0 ? Math.round(root.textSize / 3) : 0
                spacing: 4
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: field.modelData.symbol !== ""
                    text: field.modelData.symbol
                    fill: 1
                    iconSize: root.textSize
                    color: root.colContent
                }
                StyledText {
                    text: field.modelData.text
                    textFormat: Text.PlainText
                    color: root.colContent
                    font.pixelSize: root.textSize
                    font.family: root.conf.font !== "" ? root.conf.font : Appearance.font.family.main
                    font.variableAxes: Appearance.font.variableAxes.title
                }
            }
        }
    }
}
