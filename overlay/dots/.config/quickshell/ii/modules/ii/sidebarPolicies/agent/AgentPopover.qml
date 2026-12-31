pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import QtQuick

/**
 * A card that grows out of the control that opened it: Launcher3's ArrowPopup (DESIGN.md 9) on
 * a zero-size pivot at the opener's edge, so it still grows from there when the page's edge
 * pushes it aside. Lies over the whole page, above the message box, whose clip it escapes.
 * `body` is built on the first open and kept.
 */
Item {
    id: root

    /** Above the opener, or below it. */
    property bool opensUp: false
    property real cardWidth: 340
    property real padding: ClockStyle.gap
    /** Between the card and its opener. */
    property real gap: ClockStyle.gapTiny
    property bool shown: false
    property bool built: false
    property Item opener: null
    property Component body: null
    readonly property Item bodyItem: bodyLoader.item

    signal opened()
    signal dismissed()

    function open(from: Item): void {
        const at = root.mapFromItem(from, from.width / 2, root.opensUp ? 0 : from.height);
        pivot.x = at.x;
        pivot.y = at.y;
        root.opener = from;
        root.built = true;
        root.shown = true;
        card.forceActiveFocus();
        motion.open();
        root.opened();
    }

    function close(): void {
        if (!root.shown)
            return;
        root.shown = false;
        motion.close();
        root.dismissed();
    }

    function toggle(from: Item): void {
        if (root.shown)
            root.close();
        else
            root.open(from);
    }

    anchors.fill: parent
    z: 10
    // `shown` first: open() focuses the card before the fade has lifted the opacity
    // off 0, and an invisible item cannot take focus.
    visible: root.shown || pivot.opacity > 0

    // A property rather than a Connections: the page is built while it incubates.
    readonly property bool panelOpen: GlobalStates.sidebarLeftOpen
    onPanelOpenChanged: if (!root.panelOpen) root.close()

    MouseArea { // A press outside closes it and goes no further; a wheel closes and still scrolls
        anchors.fill: parent
        enabled: root.shown
        acceptedButtons: Qt.AllButtons
        onPressed: root.close()
        onWheel: wheel => {
            root.close();
            wheel.accepted = false;
        }
    }

    Item {
        id: pivot
        opacity: 0
        scale: Appearance.animationCurves.arrowPopupScale

        ArrowPopupMotion {
            id: motion
            target: pivot
        }

        StyledRectangularShadow {
            target: card
        }

        Rectangle {
            id: card
            readonly property real gutter: root.gap
            // In line with the page's own cards.
            readonly property real side: Appearance.rounding.small
            readonly property real space: root.opensUp ? pivot.y : root.height - pivot.y
            readonly property color base: Appearance.m3colors.m3surfaceContainerHigh

            width: Math.min(root.cardWidth, root.width - 2 * side)
            height: Math.min(bodyLoader.implicitHeight + 2 * root.padding, space - gutter * 2)
            // Centred on the opener, then kept on the page.
            x: Math.max(side - pivot.x, Math.min(-width / 2, root.width - side - width - pivot.x))
            y: root.opensUp ? -height - gutter : gutter
            radius: Appearance.rounding.verylarge
            // It floats over text, so the palette's colour at full alpha.
            color: Qt.rgba(base.r, base.g, base.b, 1)

            Keys.onEscapePressed: root.close()

            MouseArea { // What lands between the rows, and a wheel past a list's end
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onWheel: wheel => wheel.accepted = true
            }

            StyledFlickable {
                id: scroller
                anchors {
                    fill: parent
                    margins: root.padding
                }
                contentHeight: bodyLoader.implicitHeight
                interactive: contentHeight > height + 1
                clip: interactive

                Loader {
                    id: bodyLoader
                    width: scroller.width
                    active: root.built
                    sourceComponent: root.body
                }
            }
        }
    }
}
