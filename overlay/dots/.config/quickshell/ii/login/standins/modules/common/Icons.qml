pragma Singleton
import Quickshell

/** modules/common/Icons.qml without the network's. The codes are what services/Weather.qml here gives. */
Singleton {
    id: root

    function getBatteryIcon(percentage: int): string {
        if (percentage >= 93) return "battery_android_full";
        if (percentage >= 78) return "battery_android_6";
        if (percentage >= 64) return "battery_android_5";
        if (percentage >= 50) return "battery_android_4";
        if (percentage >= 35) return "battery_android_3";
        if (percentage >= 21) return "battery_android_2";
        if (percentage >= 7) return "battery_android_1";
        return "battery_android_0";
    }

    readonly property var weather: ({
        "113": "clear_day",
        "116": "partly_cloudy_day",
        "122": "cloud",
        "248": "foggy",
        "266": "rainy",
        "284": "rainy",
        "296": "rainy",
        "311": "rainy",
        "332": "snowing_heavy",
        "338": "snowing_heavy",
        "353": "rainy",
        "368": "cloudy_snowing",
        "386": "thunderstorm",
        "389": "thunderstorm"
    })
    function getWeatherIcon(code): string {
        return root.weather[String(code)] ?? "cloud";
    }
}
