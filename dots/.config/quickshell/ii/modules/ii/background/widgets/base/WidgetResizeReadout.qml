import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/*
 * The percentage above a widget being resized. The widget itself is the
 * preview, so this is only the number it cannot show; counter-scaled so it
 * stays legible however far the widget has been taken.
 */
Rectangle {
    id: root

    required property Item widget

    visible: root.widget.resizePreviewActive
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.top
    anchors.bottomMargin: 10 / Math.max(0.001, root.widget.effectiveScale)
    implicitWidth: readoutText.implicitWidth + 18
    implicitHeight: readoutText.implicitHeight + 8
    radius: Appearance.rounding.full
    color: Appearance.colors.colPrimary
    scale: 1 / Math.max(0.001, root.widget.effectiveScale)
    transformOrigin: Item.Bottom

    StyledText {
        id: readoutText
        anchors.centerIn: parent
        text: root.widget.resizePreviewPercent + "%"
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colOnPrimary
    }
}
