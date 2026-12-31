import QtQuick
import Quickshell.Io

/**
 * A look for the login screen: the part of `lock` in Config.qml that means something before
 * anyone is logged in, under the same names and defaults (tools/check-login.py compares
 * them), so that whatever draws or edits the one takes the other.
 */
JsonObject {
    property JsonObject blur: JsonObject {
        property bool enable: true
        property real radius: 45
    }
    property JsonObject desaturate: JsonObject {
        property bool enable: true
        property real amount: 0.25
    }
    property JsonObject colorWash: JsonObject {
        property bool enable: false
        property real amount: 0.5
    }
    property JsonObject vignette: JsonObject {
        property bool enable: true
        property real amount: 0.3
    }
    property real dim: 0.42
    property JsonObject layout: JsonObject {
        property string clock: "auto"
        property string field: "clock"
        property real vertical: 0
        property int fieldWidth: 360
        property string placeholder: ""
        property list<var> places: []
    }
    property JsonObject clock: JsonObject {
        property bool show: true
        property string style: "line"
        property string font: ""
        property int weight: 0
        property int width: 0
        property int roundness: -1
        property real size: 1
        property real lineHeight: 1
        property real spacing: 0
        property string hours: "auto"
        property string leadingZero: "auto"
        property bool showDate: true
        property string dateFormat: ""
        property string colorMain: ""
        property string colorAccent: ""
        property string colorSoft: ""
        property string colorInverse: ""
        property list<var> edits: []
        property list<var> elements: []
    }
    property JsonObject weather: JsonObject {
        property string placement: "date"
        property string style: "plain"
        property bool icon: true
        property bool temperature: true
        property bool condition: false
        property bool location: false
        property bool feelsLike: false
        property bool humidity: false
        property bool wind: false
        property real size: 1
        property string font: ""
        property string color: ""
    }
    property JsonObject widgets: JsonObject {
        property list<var> items: []
        property bool interactive: true
        property real scale: 1
        property int radius: -1
        property real opacity: 1
        property string colorOn: ""
        property string colorOff: ""
    }
    property JsonObject depth: JsonObject {
        property bool enable: false
        property real opacity: 1
        property list<string> behindSubject: ["clock"]
    }
    property JsonObject notifications: JsonObject {
        property string position: "top_right" // the clock's side is the other one
    }
    property JsonObject touchKeyboard: JsonObject {
        property string show: "auto"
        property string mode: "text"
    }
    property bool materialShapeChars: true
    property JsonObject islands: JsonObject {
        property list<string> main: ["fingerprint", "password", "confirm"]
        property list<string> left: ["battery", "capsLock", "alarm", "weather", "keyboardLayout", "keepAwake", "mode"]
        property list<string> right: ["sleep", "power", "reboot"]
        property list<string> hidden: []
    }
    property bool showChargingInfo: true
    property bool showWeather: true
}
