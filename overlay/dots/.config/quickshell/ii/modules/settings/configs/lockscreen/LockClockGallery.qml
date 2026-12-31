pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets
import qs.modules.ii.lock
import qs.services
import "../../../ii/lock/ClockStyles.js" as ClockStyles

/**
 * Every clock the lock can wear, drawn as it comes, in the colours chosen: the lock's own
 * styles with the user's one at their end, or (`desktop`) the desktop's clock widgets.
 */
Item {
    id: root

    property bool desktop: false
    readonly property var clock: LockTarget.lock.clock
    readonly property var entries: root.desktop
        ? WidgetsRegistry.allWidgets.filter(widget => widget.category === "Clock")
            .map(widget => ({ "id": `widget:${widget.widgetId}`, "name": widget.name ?? widget.title ?? widget.widgetId, "path": widget.qmlPath }))
        : ClockStyles.STYLES.map(style => ({ "id": style.id, "name": style.name, "path": "" }))
            .concat([{ "id": "custom", "name": "Your own", "path": "" }])

    readonly property real gap: 8
    readonly property int columns: Math.max(2, Math.floor((root.width + root.gap) / (128 + root.gap)))
    readonly property real cellWidth: Math.floor((root.width - root.gap * (root.columns - 1)) / root.columns)
    readonly property real cellHeight: Math.round(root.cellWidth * 0.78)

    Layout.fillWidth: true
    // Known before the cards are there, which come one by one and each to its own place.
    implicitHeight: Math.ceil(root.entries.length / root.columns) * (root.cellHeight + root.gap) - root.gap

    Repeater {
        model: root.entries
        RippleButton {
            id: card
            required property var modelData
            required property int index
            readonly property bool chosen: root.clock.style === card.modelData.id

            x: (card.index % root.columns) * (root.cellWidth + root.gap)
            y: Math.floor(card.index / root.columns) * (root.cellHeight + root.gap)
            implicitWidth: root.cellWidth
            implicitHeight: root.cellHeight
            padding: 0
            buttonRadius: Appearance.rounding.normal
            // The dark tone the light "fixed" ones are made to be read on, in either mode.
            colBackground: Appearance.m3colors.m3onSecondaryFixedVariant
            colBackgroundHover: Qt.lighter(Appearance.m3colors.m3onSecondaryFixedVariant, 1.12)
            colRipple: Appearance.m3colors.m3secondary
            borderWidth: card.chosen ? 3 : 0
            borderColor: Appearance.colors.colPrimary
            onClicked: root.clock.style = card.modelData.id

            contentItem: Item {
                Item {
                    id: frame
                    anchors {
                        fill: parent
                        margins: 12
                        bottomMargin: 32
                    }
                    Loader {
                        anchors.centerIn: parent
                        active: !root.desktop
                        // The page opens on the cards; the clocks follow into them.
                        asynchronous: true
                        sourceComponent: LockClockFace {
                            look: LockTarget.lock
                            styleId: card.modelData.id
                            pristine: card.modelData.id !== "custom"
                            still: true
                            unit: Math.min(frame.width / style.w, frame.height / style.h)
                        }
                    }
                    Loader {
                        id: widget
                        anchors.centerIn: parent
                        asynchronous: true
                        // At birth, or it opens at its place on the desktop.
                        Component.onCompleted: if (root.desktop)
                            widget.setSource(card.modelData.path, { "isPreview": true })
                        enabled: false
                        readonly property real wide: widget.item ? (widget.item.implicitWidth || widget.item.width) : 1
                        readonly property real tall: widget.item ? (widget.item.implicitHeight || widget.item.height) : 1
                        scale: Math.min(frame.width / Math.max(1, widget.wide), frame.height / Math.max(1, widget.tall))
                    }
                }
                Row {
                    anchors {
                        horizontalCenter: parent.horizontalCenter
                        bottom: parent.bottom
                        bottomMargin: 8
                    }
                    spacing: 4
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        height: 0
                        verticalAlignment: Text.AlignVCenter
                        visible: card.chosen
                        text: "check"
                        iconSize: Appearance.font.pixelSize.small
                        color: Appearance.m3colors.m3secondaryFixed
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, card.width - 40)
                        text: Translation.tr(card.modelData.name)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.m3colors.m3secondaryFixed
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
