pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services

/**
 * One colour setting: automatic, a tone of the palette, or a colour of one's own, which
 * opens its hue, strength, light and hex. The value is LockTheme's ("" for automatic).
 */
ColumnLayout {
    id: root

    property string label: ""
    property string value: ""
    signal picked(value: string)

    readonly property bool custom: root.value.startsWith("#")
    property bool opened: false
    readonly property color current: LockTheme.resolve(root.value, Appearance.m3colors.m3primaryFixed)
    readonly property var names: ({
        "primary": Translation.tr("Primary"),
        "primaryDim": Translation.tr("Primary, darker"),
        "secondary": Translation.tr("Secondary"),
        "secondaryDim": Translation.tr("Secondary, darker"),
        "tertiary": Translation.tr("Tertiary"),
        "tertiaryDim": Translation.tr("Tertiary, darker"),
        "white": Translation.tr("White"),
        "black": Translation.tr("Black")
    })

    function hex(color: color): string {
        return "#" + [color.r, color.g, color.b].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("");
    }

    Layout.fillWidth: true
    spacing: 4

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        StyledText {
            Layout.preferredWidth: 120
            Layout.minimumWidth: 0
            visible: root.label !== ""
            text: root.label
            color: Appearance.colors.colOnLayer2
            elide: Text.ElideRight
        }
        Flow {
            Layout.fillWidth: true
            spacing: 4

            Swatch {
                tip: Translation.tr("Automatic")
                symbol: "hdr_auto"
                fill: Appearance.colors.colSecondaryContainer
                colMark: Appearance.colors.colOnSecondaryContainer
                chosen: root.value === ""
                onClicked: {
                    root.opened = false;
                    root.picked("");
                }
            }
            Repeater {
                model: Object.keys(LockTheme.palette)
                Swatch {
                    required property string modelData
                    tip: root.names[modelData] ?? modelData
                    fill: LockTheme.palette[modelData]
                    chosen: root.value === modelData
                    onClicked: {
                        root.opened = false;
                        root.picked(modelData);
                    }
                }
            }
            Swatch {
                tip: Translation.tr("Your own color")
                symbol: "palette"
                fill: root.custom ? root.current : Appearance.colors.colSecondaryContainer
                colMark: root.custom ? LockTheme.on(root.current) : Appearance.colors.colOnSecondaryContainer
                chosen: root.custom
                onClicked: {
                    // Starts from the colour there is, so that opening it changes nothing yet.
                    if (!root.opened)
                        mixer.take(root.current);
                    root.opened = !root.opened;
                }
            }
        }
    }

    Revealer {
        id: fold
        Layout.fillWidth: true
        vertical: true
        reveal: root.opened

        ColumnLayout {
            id: mixer
            width: fold.width
            spacing: 4

            property real hue: 0
            property real strength: 0
            property real light: 0
            readonly property color mixed: Qt.hsla(mixer.hue, mixer.strength, mixer.light, 1)
            function take(color: color): void {
                // A grey has no hue: the last one stays.
                if (color.hslHue >= 0)
                    mixer.hue = Math.min(0.999, color.hslHue);
                mixer.strength = color.hslSaturation;
                mixer.light = color.hslLightness;
            }

            Channel {
                name: Translation.tr("Hue")
                value: mixer.hue
                onChanged: value => mixer.hue = Math.min(0.999, value)
            }
            Channel {
                name: Translation.tr("Strength")
                value: mixer.strength
                onChanged: value => mixer.strength = value
            }
            Channel {
                name: Translation.tr("Light")
                value: mixer.light
                onChanged: value => mixer.light = value
            }
            MaterialTextField {
                id: hexField
                Layout.preferredWidth: 180
                Layout.topMargin: 8
                Layout.bottomMargin: 4
                placeholderText: Translation.tr("Hex")
                font.family: Appearance.font.family.monospace
                text: root.hex(mixer.mixed)
                error: !/^#?[0-9a-f]{6}$/i.test(hexField.text.trim())
                onAccepted: {
                    if (hexField.error)
                        return;
                    const value = `#${hexField.text.trim().replace("#", "").toLowerCase()}`;
                    mixer.take(Qt.color(value));
                    root.picked(value);
                    hexField.text = Qt.binding(() => root.hex(mixer.mixed));
                }
            }
        }
    }

    component Channel: RowLayout {
        id: channel
        property string name
        property real value
        signal changed(value: real)
        Layout.fillWidth: true
        spacing: 12
        StyledText {
            Layout.preferredWidth: 120
            Layout.minimumWidth: 0
            text: channel.name
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            elide: Text.ElideRight
        }
        StyledSlider {
            Layout.fillWidth: true
            configuration: StyledSlider.Configuration.S
            value: channel.value
            onMoved: {
                channel.changed(value);
                root.picked(root.hex(mixer.mixed));
            }
        }
    }

    component Swatch: RippleButton {
        id: swatch
        property string tip
        property string symbol: ""
        property color fill
        property color colMark: LockTheme.on(swatch.fill)
        property bool chosen: false
        implicitWidth: 36
        implicitHeight: 36
        padding: 0
        buttonRadius: Appearance.rounding.full
        colBackground: "transparent"

        contentItem: Item {
            // The ring stands off the colour, which shrinks to make room for it.
            Rectangle {
                anchors.fill: parent
                radius: Appearance.rounding.full
                color: "transparent"
                border.width: 2
                border.color: Appearance.colors.colPrimary
                opacity: swatch.chosen ? 1 : 0
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: swatch.chosen ? 28 : 32
                height: width
                radius: Appearance.rounding.full
                color: swatch.fill
                border.width: 1
                border.color: ColorUtils.applyAlpha(Appearance.colors.colOnLayer2, 0.12)
                Behavior on width {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: text !== ""
                    text: swatch.symbol !== "" ? swatch.symbol : swatch.chosen ? "check" : ""
                    iconSize: 18
                    color: swatch.colMark
                }
            }
        }
        StyledToolTip {
            text: swatch.tip
        }
    }
}
