import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.clock.components

/** The empty transcript's offer: press it to choose a file, or drop one anywhere on the tab. */
RippleButton {
    id: root

    padding: 0
    implicitHeight: row.implicitHeight + ClockStyle.gap * 2
    buttonRadius: ClockStyle.radiusLarge
    buttonRadiusPressed: ClockStyle.radiusSmall
    colBackground: ColorUtils.applyAlpha(ClockStyle.colOnSurface, root.visualFocus ? 0.16 : 0.06)
    colBackgroundHover: ColorUtils.applyAlpha(ClockStyle.colOnSurface, 0.14)
    colRipple: ColorUtils.applyAlpha(ClockStyle.colOnSurface, 0.16)
    Keys.onReturnPressed: root.click()
    Keys.onEnterPressed: root.click()

    contentItem: Item {
        RowLayout {
            id: row
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: ClockStyle.gap
                rightMargin: ClockStyle.gapLarge
            }
            spacing: ClockStyle.gap

            MaterialShapeWrappedMaterialSymbol {
                text: "upload_file"
                iconSize: ClockStyle.iconNormal
                padding: ClockStyle.gap
                shape: root.hovered || root.visualFocus ? ClockStyle.morphOf(MaterialShape.Shape.Cookie9Sided) : MaterialShape.Shape.Cookie9Sided
                color: ClockStyle.colSecondaryContainer
                colSymbol: ClockStyle.colOnSecondaryContainer
                fill: 1
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Transcribe a file")
                    font.pixelSize: ClockStyle.textNormal
                    font.weight: Font.DemiBold
                    color: ClockStyle.colOnSurface
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Choose audio or video, or drop it here")
                    font.pixelSize: ClockStyle.textSmall
                    color: ClockStyle.colSubtext
                    elide: Text.ElideRight
                }
            }
        }
    }

    StyledToolTip {
        text: Translation.tr("Choose files (Ctrl+U)")
    }
}
