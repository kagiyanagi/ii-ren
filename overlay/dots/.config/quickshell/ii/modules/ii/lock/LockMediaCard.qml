import QtQuick
import qs.modules.common.media
import qs.services

/**
 * What is playing, on top of the lock screen's notifications: the shell's own Android media
 * card, in its `locked` form. Zoomed as a picture, since the card has one size.
 */
Item {
    id: root

    property real zoom: 1

    implicitHeight: card.height * root.zoom

    AndroidMediaPopup {
        id: card
        width: root.width / root.zoom
        height: 176
        scale: root.zoom
        transformOrigin: Item.TopLeft
        player: MprisController.activePlayer
        showPinButton: false
        locked: true
    }
}
