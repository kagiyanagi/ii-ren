pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/**
 * The whole tab takes files. While one is held over it, a card covers the tab and says what
 * letting go will do; the pointer needs no aim.
 */
Item {
    id: root

    property string symbol: "graphic_eq"
    property string title: Translation.tr("Drop to transcribe")
    /** While which files is not known, and for more than one of them (%1). */
    property string hint: Translation.tr("Audio or video, in any format")
    property string severalText: Translation.tr("%1 files, one after the other")

    signal dropped(var urls)

    readonly property bool over: area.containsDrag
    property var names: []

    DropArea {
        id: area
        anchors.fill: parent
        keys: ["text/uri-list"]

        // Which files is not always known yet: Dolphin's come through a portal. So it is their
        // type that is accepted, and the names show once they are there.
        function look(urls: var): void {
            root.names = Array.from(urls).map(url => decodeURIComponent(String(url).split("/").pop()));
        }
        onEntered: drag => look(drag.urls)
        onPositionChanged: drag => {
            if (root.names.length === 0)
                look(drag.urls);
        }
        onDropped: drop => {
            drop.accept(Qt.CopyAction);
            root.dropped(drop.urls);
        }
    }

    // Built for a drag and kept until it has left again.
    property bool kept: false
    onOverChanged: if (root.over) root.kept = true

    Loader {
        anchors.fill: parent
        active: root.kept
        sourceComponent: Rectangle {
            id: scrim
            color: Appearance.colors.colLayer0
            property bool up: false
            Component.onCompleted: scrim.up = Qt.binding(() => root.over)
            opacity: scrim.up ? 1 : 0
            onOpacityChanged: if (scrim.opacity === 0 && !root.over) Qt.callLater(() => root.kept = root.over)
            Behavior on opacity {
                enabled: !ClockStyle.reducedMotion
                animation: ClockStyle.motionFast.numberAnimation.createObject(this)
            }

            Rectangle {
                anchors {
                    fill: parent
                    margins: Appearance.rounding.small
                }
                radius: ClockStyle.radiusCard
                color: ClockStyle.colPrimaryContainer
                scale: scrim.up || ClockStyle.reducedMotion ? 1 : 0.96
                Behavior on scale {
                    animation: ClockStyle.motionSpatial.numberAnimation.createObject(this)
                }

                ColumnLayout {
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: ClockStyle.gapHuge
                    }
                    spacing: ClockStyle.gapTiny

                    MaterialShapeWrappedMaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.bottomMargin: ClockStyle.gapLarge
                        text: root.symbol
                        iconSize: ClockStyle.emptyShape * 0.4
                        padding: ClockStyle.emptyShape * 0.3
                        shape: scrim.up ? MaterialShape.Shape.SoftBurst : MaterialShape.Shape.Circle
                        color: ClockStyle.colPrimary
                        colSymbol: ClockStyle.colOnPrimary
                        fill: 1
                    }
                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.title
                        font.family: ClockStyle.fontTitle
                        font.variableAxes: ClockStyle.axesTitle
                        font.pixelSize: ClockStyle.textTitle
                        color: ClockStyle.colOnPrimaryContainer
                        wrapMode: Text.Wrap
                    }
                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.names.length === 0 ? root.hint : root.names.length === 1 ? root.names[0] : root.severalText.arg(root.names.length)
                        font.pixelSize: ClockStyle.textNormal
                        color: ClockStyle.colOnPrimaryContainer
                        opacity: 0.8
                        elide: Text.ElideMiddle
                    }
                }
            }
        }
    }
}
