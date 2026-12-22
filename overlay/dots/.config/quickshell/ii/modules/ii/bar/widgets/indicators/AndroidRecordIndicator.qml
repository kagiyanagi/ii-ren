pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

/**
 * Android record indicator: the status bar's screen-record chip, as legacy ii-ren drew it.
 * The screen-share chip is the same chip with `present_to_all` (ScreenShareIndicator).
 *
 * One fixed-red pill, a filled glyph and a plain clock in white. It paints its own
 * surface, so the bar's group chip stays off behind it. The clock ticks plainly, as
 * Android's does: no rolling digits, whatever that setting says.
 */
Item {
    id: root

    property bool vertical: false
    property real thickness: 32
    property bool minimal: false
    property bool loading: false
    property bool hovering: false
    property bool pressed: false
    property string timeText: "00:00"
    property string stateIcon: "videocam"

    // Legacy's chip: 26 thick with 10 at each end, never thicker than the bar allows.
    readonly property real pillThickness: Math.min(26, root.thickness)
    readonly property real pillPadding: 10
    readonly property bool showTime: !root.minimal && !root.loading
    readonly property string glyph: root.stateIcon === "videocam" ? "screen_record" : root.stateIcon

    implicitWidth: root.vertical ? root.pillThickness : content.implicitWidth + root.pillPadding * 2
    implicitHeight: root.vertical ? content.implicitHeight + root.pillPadding * 2 : root.pillThickness

    Rectangle {
        anchors.fill: parent
        radius: Appearance.rounding.full
        color: root.pressed ? Appearance.colors.colRecordChipActive
            : root.hovering ? Appearance.colors.colRecordChipHover
            : Appearance.colors.colRecordChip

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }

    GridLayout {
        id: content
        anchors.centerIn: parent
        columns: root.vertical ? 1 : 2
        columnSpacing: 4
        rowSpacing: 4

        MaterialSymbol {
            Layout.alignment: Qt.AlignCenter
            visible: !root.loading
            text: root.glyph
            fill: 1
            iconSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colOnRecordChip
        }

        // Only while the portal is still deciding: there is no clock yet to show.
        MaterialLoadingIndicator {
            Layout.alignment: Qt.AlignCenter
            visible: root.loading
            loading: root.loading
            implicitSize: Appearance.font.pixelSize.normal
            color: "transparent"
            shapeColor: Appearance.colors.colOnRecordChip
        }

        RecordTimerText {
            Layout.alignment: Qt.AlignCenter
            visible: root.showTime
            value: root.timeText
            stacked: root.vertical
            stackSpacing: -3
            pixelSize: Appearance.font.pixelSize.small
            colText: Appearance.colors.colOnRecordChip
            fontFamily: Appearance.font.family.numbers
            weight: Font.DemiBold
            animate: false
        }
    }
}
