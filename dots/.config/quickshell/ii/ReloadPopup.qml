import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

Scope {
    id: root
    property bool failed
    property string errorString

    // A failed reload keeps the generation that loaded, so Appearance is always
    // usable here. Error and success are fixed roles, never wallpaper hues.
    readonly property color colContainer: failed ? Appearance.colors.colErrorContainer : Appearance.m3colors.m3successContainer
    readonly property color colOnContainer: failed ? Appearance.colors.colOnErrorContainer : Appearance.m3colors.m3onSuccessContainer

    // Connect to the Quickshell global to listen for the reload signals.
    Connections {
        target: Quickshell

        function onReloadCompleted() {
            root.failed = false;
            popupLoader.loading = true;
        }

        function onReloadFailed(error: string) {
            // Close any existing popup before making a new one.
            popupLoader.active = false;

            root.failed = true;
            root.errorString = error;
            popupLoader.loading = true;
        }
    }

    // Keep the popup in a loader because it isn't needed most of the time
    LazyLoader {
        id: popupLoader

        PanelWindow {
            id: popup

            exclusiveZone: 0
            anchors.top: true
            margins.top: 0

            implicitWidth: rect.width + Appearance.sizes.elevationMargin * 2
            implicitHeight: rect.height + Appearance.sizes.elevationMargin * 2

            WlrLayershell.namespace: "quickshell:reloadPopup"

            // color blending is a bit odd as detailed in the type reference.
            color: "transparent"

            StyledRectangularShadow {
                target: rect
            }

            Rectangle {
                id: rect
                anchors.centerIn: parent
                color: root.colContainer

                implicitHeight: layout.implicitHeight + 30
                implicitWidth: layout.implicitWidth + 30
                radius: Appearance.rounding.small

                // Fills the whole area of the rectangle, making any clicks go to it,
                // which dismiss the popup.
                MouseArea {
                    id: mouseArea
                    anchors.fill: parent
                    onPressed: {
                        popupLoader.active = false;
                    }

                    // makes the mouse area track mouse hovering, so the hide animation
                    // can be paused when hovering.
                    hoverEnabled: true
                }

                ColumnLayout {
                    id: layout
                    spacing: 10
                    anchors {
                        top: parent.top
                        topMargin: 10
                        horizontalCenter: parent.horizontalCenter
                    }

                    StyledText {
                        font.pixelSize: Appearance.font.pixelSize.larger
                        text: root.failed ? "Quickshell: Reload failed" : "Quickshell reloaded"
                        color: root.colOnContainer
                    }

                    StyledText {
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: Appearance.font.pixelSize.small
                        text: root.errorString
                        color: root.colOnContainer
                        // When visible is false, it also takes up no space.
                        visible: root.errorString != ""
                    }
                }

                // A progress bar on the bottom of the screen, showing how long until the
                // popup is removed.
                Rectangle {
                    z: 2
                    id: bar
                    color: root.colOnContainer
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.margins: 10
                    height: 5
                    radius: Appearance.rounding.full

                    PropertyAnimation {
                        id: anim
                        target: bar
                        property: "width"
                        from: rect.width - bar.anchors.margins * 2
                        to: 0
                        duration: root.failed ? 10000 : 1000
                        onFinished: popupLoader.active = false

                        // Pause the animation when the mouse is hovering over the popup,
                        // so it stays onscreen while reading. This updates reactively
                        // when the mouse moves on and off the popup.
                        paused: mouseArea.containsMouse
                    }
                }
                // Its track
                Rectangle {
                    z: 1
                    id: barTrack
                    color: ColorUtils.transparentize(root.colOnContainer, 0.75)
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.margins: 10
                    height: 5
                    radius: Appearance.rounding.full
                    width: rect.width - bar.anchors.margins * 2
                }

                // We could set `running: true` inside the animation, but the width of the
                // rectangle might not be calculated yet, due to the layout.
                // In the `Component.onCompleted` event handler, all of the component's
                // properties and children have been initialized.
                Component.onCompleted: anim.start()
            }
        }
    }
}
