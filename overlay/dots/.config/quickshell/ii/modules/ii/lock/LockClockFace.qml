pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import "ClockStyles.js" as ClockStyles

/**
 * One clock style, drawn from its list of parts (ClockStyles.js), with the user's own
 * font, colours and changes on it. Text is laid out at its final size, never scaled.
 */
Item {
    id: root

    property string styleId: "line"
    // Screen pixels per style unit.
    property real unit: 1
    // A gallery's thumbnail: the style as it comes, without the changes made to its parts.
    property bool pristine: false
    // Nothing ticks by the second while it is on.
    property bool still: false
    // Drawn at its own size, not scaled down in a preview: the letters may be bitmaps.
    property bool crisp: false
    // { id, x, y } of a part under the hand, before it is saved.
    property var live: null

    // The lock's settings, or the login screen's of the same form.
    property var look: Config.options.lock
    readonly property var conf: root.look.clock
    // Read once: every read of a list in the config copies it.
    readonly property var edits: root.pristine ? [] : ClockStyles.toArray(root.conf.edits)
    readonly property var style: ClockStyles.resolve(root.styleId, root.styleId === "custom" ? root.conf.elements : [], root.edits)
    readonly property var parts: root.style.parts
    readonly property real lineHeight: root.pristine ? 1 : root.conf.lineHeight

    implicitWidth: root.style.w * root.unit
    implicitHeight: root.style.h * root.unit * root.lineHeight

    readonly property color colMain: LockTheme.resolve(root.conf.colorMain, Appearance.m3colors.m3primaryFixed)
    readonly property color colAccent: LockTheme.resolve(root.conf.colorAccent, Appearance.m3colors.m3primaryFixedDim)
    readonly property color colSoft: LockTheme.resolve(root.conf.colorSoft, Appearance.m3colors.m3secondaryFixedDim)
    readonly property color colInverse: LockTheme.resolve(root.conf.colorInverse, LockTheme.on(root.colMain))
    function roleColor(role: string): color {
        return role === "accent" ? root.colAccent : role === "soft" ? root.colSoft
            : role === "inverse" ? root.colInverse : LockTheme.resolve(role === "main" ? "" : role, root.colMain);
    }

    // Bumped as parts are made: itemAt() announces nothing.
    property int made: 0
    function partAt(index: int): Item {
        return root.made >= 0 ? repeater.itemAt(index) : null;
    }
    // A style is centred by what it shows, so one digit or a short day does not hang to a
    // side. Not the user's own: there a part stays where it was put.
    readonly property real drift: {
        if (root.styleId === "custom")
            return 0;
        let from = Infinity;
        let to = -Infinity;
        for (let i = 0; i < repeater.count; i++) {
            const part = root.partAt(i);
            if (!part)
                continue;
            from = Math.min(from, part.restFrom);
            to = Math.max(to, part.restFrom + part.restWidth);
        }
        return to > from ? (from + to) / 2 : 0;
    }

    // ── What the parts say ──────────────────────────────────────────────────
    SystemClock {
        id: clock
        enabled: root.visible
        precision: !root.still && ClockStyles.needsSeconds(root.parts) ? SystemClock.Seconds : SystemClock.Minutes
    }
    readonly property date now: clock.date
    readonly property bool twelve: root.conf.hours === "auto" ? DateTime.use12HourClock : root.conf.hours === "12"
    readonly property bool padded: root.conf.leadingZero === "auto"
        ? (!root.twelve || (Config.options.time.format ?? "").includes("hh")) : root.conf.leadingZero === "on"
    readonly property string hours: {
        const h = root.twelve ? (root.now.getHours() % 12 || 12) : root.now.getHours();
        return root.padded ? String(h).padStart(2, "0") : String(h);
    }
    readonly property string minutes: String(root.now.getMinutes()).padStart(2, "0")

    function format(qtFormat: string): string {
        return Qt.locale().toString(root.now, qtFormat);
    }
    function timeText(v: string): string {
        switch (v) {
        case "HM": return `${root.hours}:${root.minutes}`;
        case "H": return root.hours;
        case "M": return root.minutes;
        case "S": return String(root.now.getSeconds()).padStart(2, "0");
        case "AP": return root.now.getHours() < 12 ? Qt.locale().amText : Qt.locale().pmText;
        // A tile of its own is never left empty.
        case "h1": return root.hours.padStart(2, "0")[0];
        case "h2": return root.hours.padStart(2, "0")[1];
        case "m1": return root.minutes[0];
        case "m2": return root.minutes[1];
        }
        return root.format(v);
    }
    function tokenText(token: string): string {
        switch (token) {
        case "time": return root.timeText("HM");
        case "user": return SystemInfo.username;
        case "battery": return Battery.available ? `${Battery.percent}%` : "";
        case "weather": return `${Weather.data?.temp ?? ""} ${Weather.data?.wDesc ?? ""}`.trim();
        case "greeting": {
            const hour = root.now.getHours();
            return hour < 5 ? Translation.tr("Good night") : hour < 12 ? Translation.tr("Good morning")
                : hour < 18 ? Translation.tr("Good afternoon") : Translation.tr("Good evening");
        }
        }
        return root.format(token);
    }
    function partText(part): string {
        if (part.kind === "time")
            return root.timeText(part.v);
        if (part.kind === "date")
            return root.format(part.v);
        return String(part.v ?? "").replace(/\{([^}]+)\}/g, (match, token) => root.tokenText(token));
    }
    function level(name: string): real {
        const minutes = root.now.getHours() * 60 + root.now.getMinutes();
        return name === "battery" ? (Battery.available ? Battery.percentage : 1)
            : name === "day" ? minutes / 1440 : name === "hour" ? (minutes % 720) / 720 : root.now.getMinutes() / 60;
    }

    // ── The parts ───────────────────────────────────────────────────────────
    Repeater {
        id: repeater
        // A count, not the list: a changed part updates in place.
        model: root.parts.length
        onItemAdded: root.made++
        onItemRemoved: root.made++

        Item {
            id: part
            required property int index
            readonly property var given: root.parts[part.index] ?? ({})
            readonly property string partId: part.given.id ?? ""
            readonly property var edit: ClockStyles.editFor(root.edits, root.styleId, part.partId)
            readonly property var spec: part.edit?.v !== undefined ? Object.assign({}, part.given, { "v": part.edit.v }) : part.given
            readonly property var moved: root.live?.id === part.partId ? root.live : part.edit
            readonly property bool textual: ClockStyles.isText(part.spec)
            readonly property string align: ClockStyles.get(part.spec, "a")
            readonly property color partColor: part.edit?.color ? LockTheme.resolve(part.edit.color, root.colMain)
                : root.roleColor(ClockStyles.get(part.spec, "c"))
            readonly property real boxWidth: (part.spec.bw ?? 0) * part.grow * root.unit
            readonly property real boxHeight: (part.spec.bh ?? 0) * part.grow * root.unit
            // A figure has no letters to resize: its size setting is a factor.
            readonly property real grow: part.textual ? 1 : (part.edit?.size ?? 1)

            width: loader.item?.implicitWidth ?? 0
            height: loader.item?.implicitHeight ?? 0
            // From the middle of the style, without the user's own moves; see drift.
            readonly property bool upright: Math.abs(ClockStyles.get(part.spec, "rot")) === 90
            readonly property real restWidth: part.upright ? part.height : part.width
            readonly property real restFrom: (part.spec.x ?? 0) * root.unit
                - (part.align === "l" ? 0 : part.align === "r" ? part.restWidth : part.restWidth / 2)
            // What an editor frames: the letters, not the air of their line.
            readonly property real inkMiddle: loader.item?.middle ?? part.height / 2
            readonly property real inkHeight: loader.item?.inkHeight ?? part.height

            x: root.width / 2 - root.drift + ((part.spec.x ?? 0) + (part.moved?.x ?? 0)) * root.unit
                - (part.align === "l" ? 0 : part.align === "r" ? part.width : part.width / 2)
            y: (((part.spec.y ?? 0) - (root.style.top ?? 0)) * root.lineHeight + (part.moved?.y ?? 0)) * root.unit - part.inkMiddle
            rotation: ClockStyles.get(part.spec, "rot") + (part.edit?.rot ?? 0)
            opacity: ClockStyles.get(part.spec, "op")
            visible: !(part.edit?.hide ?? false)
            // A see-through letter would show where its own strokes cross.
            layer.enabled: part.textual && opacity < 1

            Loader {
                id: loader
                sourceComponent: part.spec.kind === "rect" ? rect : part.spec.kind === "shape" ? shape
                    : part.spec.kind === "ring" ? ring : part.spec.kind === "bar" ? bar
                    : part.spec.kind === "dial" ? dial : part.spec.kind === "hand" ? hand
                    : part.spec.kind === "week" ? week : label
            }

            Component {
                id: label
                LockClockText {
                    face: root
                    part: part.spec
                    edit: part.edit
                    crisp: root.crisp && part.rotation % 360 === 0
                    text: root.partText(part.spec)
                    color: part.partColor
                }
            }
            Component {
                id: week
                Row {
                    spacing: 12 * root.unit
                    readonly property int first: Config.options.time.firstDayOfWeek ?? 0
                    readonly property int today: (root.now.getDay() + 6) % 7
                    Repeater {
                        model: 7
                        Rectangle {
                            id: day
                            required property int index
                            // 0 is Monday here, as in the calendar's own setting.
                            readonly property int weekday: (day.index + parent.first) % 7
                            readonly property bool current: day.weekday === parent.today
                            implicitWidth: dayText.fontPixels * 1.9
                            implicitHeight: day.implicitWidth
                            radius: Appearance.rounding.full
                            color: day.current ? part.partColor : "transparent"
                            LockClockText {
                                id: dayText
                                face: root
                                part: part.spec
                                edit: part.edit
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height / 2 - middle
                                text: Qt.locale().dayName((day.weekday + 1) % 7, Locale.NarrowFormat)
                                color: day.current ? root.colInverse : part.partColor
                            }
                        }
                    }
                }
            }
            Component {
                id: rect
                Rectangle {
                    implicitWidth: part.boxWidth
                    implicitHeight: part.boxHeight
                    radius: Math.min(width, height, 2 * (part.spec.rad ?? 0) * part.grow * root.unit) / 2
                    color: part.partColor
                }
            }
            Component {
                id: shape
                MaterialShape {
                    implicitSize: part.boxWidth
                    shapeString: part.spec.v
                    color: part.partColor
                }
            }
            Component {
                id: ring
                CircularProgress {
                    implicitSize: Math.round(part.boxWidth)
                    lineWidth: Math.round((part.spec.line ?? 12) * part.grow * root.unit)
                    value: root.level(part.spec.v)
                    enableAnimation: false
                    colPrimary: part.partColor
                    colSecondary: Qt.alpha(part.partColor, 0.24)
                }
            }
            Component {
                id: bar
                Rectangle {
                    implicitWidth: part.boxWidth
                    implicitHeight: part.boxHeight
                    radius: height / 2
                    color: Qt.alpha(part.partColor, 0.24)
                    Rectangle {
                        width: Math.max(height, parent.width * root.level(part.spec.v))
                        height: parent.height
                        radius: height / 2
                        color: part.partColor
                    }
                }
            }
            Component {
                id: dial
                Item {
                    implicitWidth: part.boxWidth
                    implicitHeight: part.boxHeight
                    Repeater {
                        model: 12
                        Item {
                            id: mark
                            required property int index
                            anchors.fill: parent
                            rotation: mark.index * 30
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: (mark.index % 3 === 0 ? 14 : 8) * root.unit
                                height: (mark.index % 3 === 0 ? 32 : 18) * root.unit
                                radius: width / 2
                                color: part.partColor
                            }
                        }
                    }
                }
            }
            Component {
                id: hand
                // Twice its length, so that it turns about the dial's middle.
                Item {
                    implicitWidth: part.boxWidth
                    implicitHeight: part.boxHeight * 2
                    rotation: root.level(part.spec.v) * 360
                    Rectangle {
                        width: parent.width
                        height: parent.height / 2 + width / 2
                        radius: width / 2
                        color: part.partColor
                    }
                }
            }
        }
    }
}
