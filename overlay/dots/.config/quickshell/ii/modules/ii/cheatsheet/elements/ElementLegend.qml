pragma ComponentBehavior: Bound

import "elements_format.js" as Format
import "elements_theme.js" as ETheme
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * What the colours mean. Families and blocks are chips that pick theirs out of the table;
 * a trend is its ramp, with a marker at the element being previewed.
 */
Rectangle {
    id: root
    required property var mode
    required property var domain
    required property bool dark
    property bool logarithmic: false
    // The family or block picked out of the table, "" for all.
    property string picked: ""
    // Where the previewed element sits on the ramp, 0..1; below 0 is unknown.
    property real position: -1
    signal pick(string key)

    readonly property bool trend: root.mode.key !== null
    readonly property var keys: root.mode.id === "family" ? ETheme.familyOrder : ETheme.blockOrder

    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1

    // A ramp's end, in the quantity the mode is named after (see `negate`).
    function endText(value, symbol) {
        const shown = root.mode.negate ? -value : value;
        const text = root.mode.negate ? Format.signed(shown) : Format.number(shown);
        return `${symbol} ${text} ${root.mode.unit}`.trim();
    }

    Loader {
        anchors.fill: parent
        anchors.margins: root.trend && root.height >= 140 ? 16 : 8
        sourceComponent: root.trend ? ramp : chips
    }

    Component {
        id: chips
        Item {
            id: chipArea
            readonly property int gap: 4
            // As many rows as leave a chip its 28px: two columns of five at 1080p.
            readonly property int rows: Math.max(1, Math.min(Math.ceil(root.keys.length / 2),
                Math.floor((chipArea.height + chipArea.gap) / (28 + chipArea.gap))))
            GridLayout {
                anchors.fill: parent
                flow: GridLayout.TopToBottom
                rows: chipArea.rows
                rowSpacing: chipArea.gap
                columnSpacing: chipArea.gap

                Repeater {
                    model: root.keys
                    delegate: LegendChip {}
                }
            }
        }
    }

    component LegendChip: RippleButton {
        id: chip
        required property string modelData
        readonly property bool on: root.picked === chip.modelData
        readonly property color swatch: root.mode.id === "family"
            ? ETheme.familyColor(chip.modelData, root.dark) : ETheme.blockColor(chip.modelData, root.dark)

        Layout.fillWidth: true
        Layout.preferredWidth: 0
        Layout.fillHeight: true
        Layout.maximumHeight: 40
        implicitHeight: 28
        buttonRadius: Appearance.rounding.full
        colBackground: ColorUtils.transparentize(chip.swatch, chip.on ? 0.6 : 1)
        colBackgroundHover: ColorUtils.transparentize(chip.swatch, chip.on ? 0.5 : 0.8)
        colRipple: ColorUtils.transparentize(chip.swatch, 0.5)
        onClicked: root.pick(chip.on ? "" : chip.modelData)

        contentItem: RowLayout {
            spacing: 8
            Rectangle {
                Layout.leftMargin: 8
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 16
                implicitHeight: 16
                radius: Appearance.rounding.full
                color: chip.swatch
                MaterialSymbol { // the second cue, beside the fill
                    anchors.centerIn: parent
                    visible: chip.on
                    iconSize: Appearance.font.pixelSize.smaller
                    color: ColorUtils.mostReadable(chip.swatch, ["#FFFFFF", "#000000"])
                    text: "check"
                }
            }
            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.variableAxes: chip.on ? Appearance.font.variableAxes.title : Appearance.font.variableAxes.main
                color: Appearance.colors.colOnLayer1
                text: root.mode.id === "family" ? Translation.tr(Format.capitalised(chip.modelData))
                    : Translation.tr("%1 block").arg(chip.modelData)
            }
        }
    }

    Component {
        id: ramp
        ColumnLayout {
            id: rampBody
            spacing: 8

            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.family: Appearance.font.family.title
                font.pixelSize: Appearance.font.pixelSize.normal
                font.variableAxes: Appearance.font.variableAxes.title
                color: Appearance.colors.colOnLayer1
                text: Translation.tr(root.mode.name)
            }
            Item {
                Layout.fillHeight: true
            }
            Item {
                id: scale
                Layout.fillWidth: true
                implicitHeight: 28

                Row {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    spacing: 2
                    Repeater {
                        id: steps
                        model: ETheme.trendDark.length
                        delegate: Rectangle {
                            required property int index
                            readonly property bool first: index === 0
                            readonly property bool last: index === steps.count - 1
                            width: (scale.width - 2 * (steps.count - 1)) / steps.count
                            height: 16
                            topLeftRadius: first ? height / 2 : Appearance.rounding.unsharpen
                            bottomLeftRadius: topLeftRadius
                            topRightRadius: last ? height / 2 : Appearance.rounding.unsharpen
                            bottomRightRadius: topRightRadius
                            color: ETheme.trendColor(index, root.dark)
                        }
                    }
                }
                Rectangle { // the previewed element
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: -4
                    width: 4
                    height: 24
                    radius: Appearance.rounding.full
                    color: Appearance.colors.colOnLayer1
                    x: Math.max(0, root.position) * (scale.width - width)
                    opacity: root.position >= 0 ? 1 : 0
                    Behavior on x {
                        animation: Appearance.animation.elementMoveSmall.numberAnimation.createObject(this)
                    }
                    Behavior on opacity {
                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8
                RampEnd {
                    text: root.endText(root.domain.min, root.domain.lowest)
                }
                Item {
                    Layout.fillWidth: true
                }
                RampEnd {
                    text: root.endText(root.domain.max, root.domain.highest)
                }
            }
            Item {
                Layout.fillHeight: true
            }
            StyledText {
                Layout.fillWidth: true
                visible: root.height >= 140
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnSurfaceVariant
                text: root.logarithmic ? Translation.tr("Logarithmic · Grey is not measured") : Translation.tr("Grey is not measured")
            }
        }
    }

    component RampEnd: StyledText {
        font.family: Appearance.font.family.numbers
        font.pixelSize: Appearance.font.pixelSize.smallie
        color: Appearance.colors.colOnLayer1
    }
}
