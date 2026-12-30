import "elements_format.js" as Format
import "elements_theme.js" as ETheme
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * The element under the pointer or the arrow keys, in the space every periodic table leaves
 * above its transition metals. It stands in for 118 tooltips, and nothing covers a tile.
 */
Rectangle {
    id: root
    property var element: null
    required property color accent
    required property color ink
    // The quantity the table is coloured by, shown first; empty for family and block.
    property string readingLabel: ""
    property string reading: ""
    property bool nothingFound: false

    readonly property bool idle: root.element === null || root.nothingFound
    readonly property bool roomy: root.height >= 140

    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1

    RowLayout {
        anchors.fill: parent
        anchors.margins: root.roomy ? 16 : 8
        spacing: root.roomy ? 20 : 12

        MaterialShape {
            Layout.alignment: Qt.AlignVCenter
            implicitSize: Math.min(136, root.height - (root.roomy ? 32 : 16))
            shapeString: root.idle ? "Cookie9Sided" : ETheme.familyShapes[root.element.category]
            color: root.idle ? Appearance.colors.colSecondaryContainer : root.accent
            Behavior on color {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
            }

            MaterialSymbol {
                anchors.centerIn: parent
                visible: root.idle
                iconSize: Math.round(parent.height * 0.36)
                color: Appearance.colors.colOnSecondaryContainer
                text: root.nothingFound ? "search_off" : "experiment"
            }
            StyledText {
                anchors.centerIn: parent
                visible: !root.idle
                font.family: Appearance.font.family.title
                font.pixelSize: root.roomy ? Appearance.font.pixelSize.hugeass * 2 : Appearance.font.pixelSize.hugeass
                font.variableAxes: Appearance.font.variableAxes.titleRounded
                color: root.ink
                text: root.element?.symbol ?? ""
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.family: Appearance.font.family.title
                font.pixelSize: Appearance.font.pixelSize.hugeass
                font.variableAxes: Appearance.font.variableAxes.title
                color: Appearance.colors.colOnLayer1
                text: root.nothingFound ? Translation.tr("No element matches")
                    : root.idle ? Translation.tr("118 elements") : root.element.name
            }
            StyledText {
                Layout.fillWidth: true
                elide: root.idle ? Text.ElideNone : Text.ElideRight
                wrapMode: root.idle ? Text.WordWrap : Text.NoWrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnSurfaceVariant
                text: root.nothingFound ? Translation.tr("Search by symbol, name or atomic number")
                    : root.idle ? (PanelFamily.touchFirst ? Translation.tr("Tap one for everything about it")
                        : Translation.tr("Point at one to preview it, click it for everything"))
                    : [Format.capitalised(root.element.category),
                        Translation.tr("Group %1").arg(root.element.group),
                        Translation.tr("Period %1").arg(root.element.period)].join(" · ")
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 12
                visible: !root.idle && root.roomy
                spacing: 24

                Fact {
                    visible: root.readingLabel !== ""
                    label: root.readingLabel
                    value: root.reading
                }
                Fact {
                    label: Translation.tr("Configuration")
                    value: Format.configuration(root.element)
                }
                Fact {
                    visible: root.readingLabel === ""
                    label: Translation.tr("Atomic mass")
                    value: `${root.element?.mass ?? "—"} u`
                }
                Fact {
                    label: Translation.tr("State")
                    value: root.element?.phase ?? "—"
                }
                Item {
                    Layout.fillWidth: true
                }
            }
        }
    }

    component Fact: ColumnLayout {
        id: fact
        required property string label
        required property string value
        spacing: 0
        StyledText {
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnSurfaceVariant
            text: fact.label
        }
        StyledText {
            font.family: Appearance.font.family.numbers
            font.pixelSize: Appearance.font.pixelSize.normal
            font.variableAxes: Appearance.font.variableAxes.title
            color: Appearance.colors.colOnLayer1
            text: fact.value
        }
    }
}
