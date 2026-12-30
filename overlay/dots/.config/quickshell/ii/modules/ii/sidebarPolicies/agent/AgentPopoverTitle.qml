import QtQuick
import QtQuick.Layouts
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/** What a popover is asking, over its choices. */
StyledText {
    Layout.fillWidth: true
    Layout.leftMargin: ClockStyle.gapTiny
    Layout.rightMargin: ClockStyle.gapTiny
    Layout.topMargin: ClockStyle.gapTiny
    Layout.bottomMargin: ClockStyle.gapTiny
    wrapMode: Text.Wrap
    font.family: ClockStyle.fontTitle
    font.variableAxes: ClockStyle.axesTitle
    font.pixelSize: ClockStyle.textLarge
    color: ClockStyle.colOnSurface
}
