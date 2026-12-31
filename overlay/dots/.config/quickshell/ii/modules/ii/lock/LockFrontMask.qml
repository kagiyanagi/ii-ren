pragma ComponentBehavior: Bound
import QtQuick
import qs.services

/**
 * The shapes of the desktop widgets that stand in front of the subject, for LockDepth to
 * leave out. They are drawn in the window under the lock, whose textures do not reach here,
 * so each is a picture of the widget, laid where the widget is: taken again when its size or
 * the minute changes, which is when a widget's outline does.
 */
Item {
    id: root

    // DepthEffect.fronts of the screen: { canvas, widgets }.
    property var fronts: null

    Repeater {
        model: root.fronts?.widgets ?? []

        Image {
            id: shape

            required property var modelData
            readonly property Item widget: shape.modelData?.widgetItem ?? null
            readonly property Item canvas: root.fronts?.canvas ?? null
            property var taken: null

            x: (shape.canvas?.x ?? 0) + (shape.widget?.x ?? 0)
            y: (shape.canvas?.y ?? 0) + (shape.widget?.y ?? 0)
            width: shape.widget?.width ?? 0
            height: shape.widget?.height ?? 0
            scale: shape.widget?.scale ?? 1
            opacity: shape.widget?.opacity ?? 0
            source: shape.taken?.url ?? ""
            cache: false

            function take(): void {
                if (!shape.widget || shape.width < 1 || shape.height < 1)
                    return;
                shape.widget.grabToImage(result => shape.taken = result,
                    Qt.size(Math.ceil(shape.width * shape.scale), Math.ceil(shape.height * shape.scale)));
            }
            Component.onCompleted: retake.again()
            onWidgetChanged: retake.again()
            onWidthChanged: retake.again()
            onHeightChanged: retake.again()

            Connections {
                target: DateTime
                function onTimeChanged(): void {
                    retake.again();
                }
            }
            // Once as soon as it has changed, once more when it has stopped moving.
            Timer {
                id: retake
                property int left: 0
                function again(): void {
                    retake.left = 2;
                    retake.interval = 60;
                    retake.restart();
                }
                onTriggered: {
                    shape.take();
                    if (--retake.left <= 0)
                        return;
                    retake.interval = 900;
                    retake.restart();
                }
            }
        }
    }
}
