pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

/**
 * The weather where the shell last knew the computer to be, asked anew: what was true at the
 * last logout is not weather. Empty until an answer comes, so nothing is shown before it.
 */
Singleton {
    id: root

    readonly property var place: Config.given.weather ?? null
    readonly property bool wanted: root.place !== null && root.place.lat !== undefined && (Config.options.lock?.showWeather ?? false)
    property var data: ({})
    // The network often comes up after the login screen does.
    property int misses: 0

    readonly property Timer again: Timer {
        interval: root.misses === 0 ? 30 * 60000 : Math.min(root.misses, 10) * 6000
        onTriggered: root.ask()
    }
    onWantedChanged: root.ask()
    Component.onCompleted: root.ask()

    function ask(): void {
        if (!root.wanted)
            return;
        const request = new XMLHttpRequest();
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE)
                return;
            try {
                root.take(JSON.parse(request.responseText).current);
                root.misses = 0;
            } catch (error) {
                root.misses++;
            }
            root.again.restart();
        };
        request.open("GET", `https://api.open-meteo.com/v1/forecast?latitude=${Number(root.place.lat)}&longitude=${Number(root.place.lon)}`
            + "&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m&timezone=auto");
        request.send();
    }
    function take(current): void {
        const imperial = root.place.imperial === true;
        const degrees = celsius => imperial ? `${Math.round(celsius * 9 / 5 + 32)}°F` : `${Math.round(celsius)}°C`;
        const code = root.icon(current.weather_code);
        root.data = {
            "temp": degrees(current.temperature_2m),
            "tempFeelsLike": degrees(current.apparent_temperature),
            "humidity": `${current.relative_humidity_2m}%`,
            "wind": imperial ? `${Math.round(current.wind_speed_10m * 0.621371)} mph` : `${Math.round(current.wind_speed_10m)} km/h`,
            "city": root.place.city ?? "",
            "wCode": code,
            "wDesc": root.words(code)
        };
    }
    // services/Weather.qml's own table, from the WMO's codes to the ones the icons go by.
    function icon(wmo: int): int {
        return wmo <= 1 ? 113 : wmo === 2 ? 116 : wmo === 3 ? 122 : wmo <= 48 ? 248 : wmo <= 55 ? 266 : wmo <= 57 ? 284
            : wmo <= 65 ? 296 : wmo <= 67 ? 311 : wmo <= 77 ? 332 : wmo <= 82 ? 353 : wmo <= 86 ? 368 : wmo === 95 ? 386 : 389;
    }
    function words(code: int): string {
        switch (code) {
        case 113: return Translation.tr("Clear");
        case 116: return Translation.tr("Partly Cloudy");
        case 122: return Translation.tr("Overcast");
        case 248: return Translation.tr("Fog");
        case 266:
        case 284: return Translation.tr("Light Drizzle");
        case 296: return Translation.tr("Light Rain");
        case 311: return Translation.tr("Heavy Rain");
        case 332: return Translation.tr("Moderate Snow");
        case 338: return Translation.tr("Heavy Snow");
        case 353:
        case 368: return Translation.tr("Light Rain Shower");
        }
        return Translation.tr("Heavy Rain with Thunder");
    }
}
