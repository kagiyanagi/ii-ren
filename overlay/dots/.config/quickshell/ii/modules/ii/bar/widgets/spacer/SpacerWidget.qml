import QtQuick
import qs
import qs.modules.common

/** Empty room between two widgets. It draws nothing except in Edit Mode, where it can be grabbed. */
Item {
    id: root

    property bool vertical: false
    readonly property real size: Config.options.bar.spacer.size

    implicitWidth: root.vertical ? Appearance.sizes.verticalBarWidth : root.size
    implicitHeight: root.vertical ? root.size : Appearance.sizes.baseBarHeight

    Behavior on implicitWidth {
        animation: Appearance.animation.barResize.numberAnimation.createObject(this)
    }
    Behavior on implicitHeight {
        animation: Appearance.animation.barResize.numberAnimation.createObject(this)
    }

    Rectangle {
        anchors.centerIn: parent
        visible: GlobalStates.editMode
        width: root.vertical ? Appearance.sizes.baseVerticalBarWidth - 16 : root.size
        height: root.vertical ? root.size : Appearance.sizes.baseBarHeight - 16
        radius: Math.min(width, height, Appearance.rounding.small * 2) / 2
        color: Appearance.colors.colLayer1Hover
    }
}
