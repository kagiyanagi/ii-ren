pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import qs.services
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

/**
 * A saved recording: its first frame (tap to play), its length, and the pill of
 * actions the screenshot preview has. Plays its own exit before `closed`; the
 * clock stops under the pointer and restarts in full when it leaves.
 */
Item {
    id: root

    required property string path
    // The pill hugs the card's outer edge, as the screenshot preview's does.
    property bool alignRight: false
    signal closed()
    signal editRequested()

    readonly property real cardWidth: 336
    property string framePath: ""
    property real duration: 0
    property bool leaving: false

    implicitWidth: root.cardWidth
    implicitHeight: thumb.height + 8 + toolbar.height

    function close(): void {
        if (root.leaving)
            return;
        root.leaving = true;
        openAnim.stop();
        closeAnim.restart();
    }

    function lengthText(seconds: real): string {
        const total = Math.max(0, Math.round(seconds));
        const m = Math.floor(total / 60);
        const s = total % 60;
        return `${m}:${("0" + s).slice(-2)}`;
    }

    HoverHandler {
        id: cardHover
    }

    Timer {
        interval: Config.options.cornerPopups.videoEditor.timeout * 1000
        running: interval > 0 && !cardHover.hovered && !root.leaving
        onTriggered: root.close()
    }

    // First frame and length; the card holds its 16:9 slot while they load.
    Process {
        running: root.path !== ""
        command: ["python3", Directories.processVideoScriptPath, "thumbnails", root.path, "1", Directories.tempImages]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(String(line).trim());
                    if (data.event === "thumbnail")
                        root.framePath = data.path;
                } catch (e) {}
            }
        }
    }
    Process {
        running: root.path !== ""
        command: ["python3", Directories.processVideoScriptPath, "probe", root.path]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(String(line).trim());
                    if (data.ok)
                        root.duration = Number(data.duration || 0);
                } catch (e) {}
            }
        }
    }

    opacity: 0
    scale: 0.8
    Component.onCompleted: openAnim.restart()

    ParallelAnimation {
        id: openAnim
        NumberAnimation {
            target: root
            property: "scale"
            to: 1
            duration: Appearance.animation.elementMoveEnter.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
        }
        NumberAnimation {
            target: root
            property: "opacity"
            to: 1
            duration: Appearance.animation.elementMoveFast.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveEffects
        }
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation {
            target: root
            property: "scale"
            to: 0.8
            duration: Appearance.animation.elementMoveExit.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasizedAccel
        }
        NumberAnimation {
            target: root
            property: "opacity"
            to: 0
            duration: Appearance.animation.elementMoveExit.duration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveEffects
        }
        onFinished: root.closed()
    }

    StyledRectangularShadow {
        target: thumb
    }

    // The frame is the control: a tap plays the recording.
    RippleButton {
        id: thumb
        width: root.cardWidth
        height: Math.round(root.cardWidth * 9 / 16)
        padding: 0
        buttonRadius: Appearance.rounding.large
        colBackground: Appearance.colors.colLayer2
        colBackgroundHover: Appearance.colors.colLayer2Hover
        colRipple: Appearance.colors.colLayer2Active
        onClicked: {
            Qt.openUrlExternally("file://" + root.path);
            root.close();
        }
        StyledToolTip {
            text: Translation.tr("Play")
        }

        contentItem: ClippingRectangle {
            radius: thumb.buttonRadius
            color: "transparent"

            MaterialSymbol {
                anchors.centerIn: parent
                visible: frameImage.status !== Image.Ready
                text: "movie"
                iconSize: 40
                color: Appearance.colors.colOnSurfaceVariant
            }

            Image {
                id: frameImage
                anchors.fill: parent
                source: root.framePath !== "" ? "file://" + encodeURI(root.framePath) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }

            // Length chip: a tonal surface, readable over any frame.
            Rectangle {
                visible: root.duration > 0
                anchors {
                    left: parent.left
                    bottom: parent.bottom
                    margins: 12
                }
                implicitWidth: chipRow.implicitWidth + 16
                implicitHeight: 28
                radius: Appearance.rounding.full
                color: Appearance.colors.colSurfaceContainerHigh

                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 4
                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "play_arrow"
                        fill: 1
                        iconSize: 16
                        color: Appearance.colors.colOnSurface
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.lengthText(root.duration)
                        font.family: Appearance.font.family.numbers
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.variableAxes: Appearance.font.variableAxes.title
                        color: Appearance.colors.colOnSurface
                    }
                }
            }
        }
    }

    StyledRectangularShadow {
        target: toolbar
    }

    Rectangle {
        id: toolbar
        x: root.alignRight ? root.cardWidth - width : 0
        y: thumb.height + 8
        width: actions.implicitWidth + 16
        height: 64
        radius: Appearance.rounding.full
        color: Appearance.colors.colLayer0

        Row {
            id: actions
            anchors.centerIn: parent
            spacing: 8

            CardButton {
                symbol: "keyboard_double_arrow_left"
                tip: Translation.tr("Dismiss")
                onClicked: root.close()
            }
            CardButton {
                symbol: "movie_edit"
                label: Translation.tr("Edit")
                onClicked: {
                    root.editRequested();
                    root.close();
                }
            }
            CardButton {
                symbol: "folder_open"
                tip: Translation.tr("Show in folder")
                onClicked: {
                    Quickshell.execDetached(["bash", "-c",
                        'gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 '
                        + '--method org.freedesktop.FileManager1.ShowItems "[\'file://$1\']" "" >/dev/null 2>&1 || xdg-open "$(dirname "$1")"',
                        "_", root.path]);
                    root.close();
                }
            }
            CardButton {
                symbol: "delete"
                danger: true
                tip: Translation.tr("Move to trash")
                onClicked: {
                    Quickshell.execDetached(["gio", "trash", "--", root.path]);
                    root.close();
                }
            }
        }
    }

    // The screenshot preview's button, so the two corner cards read as one family.
    component CardButton: RippleButton {
        id: btn
        property string symbol
        property string label: ""
        property string tip: ""
        property bool danger: false
        readonly property color colContent: btn.danger && btn.hovered ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnPrimaryContainer

        implicitHeight: 48
        implicitWidth: btn.label.length > 0 ? btnRow.implicitWidth + 32 : 48
        buttonRadius: Appearance.rounding.full
        colBackground: Appearance.colors.colPrimaryContainer
        colBackgroundHover: btn.danger ? Appearance.colors.colErrorContainerHover : Appearance.colors.colPrimaryContainerHover
        colRipple: btn.danger ? Appearance.colors.colErrorContainerActive : Appearance.colors.colPrimaryContainerActive

        StyledToolTip {
            text: btn.tip
            extraVisibleCondition: btn.tip.length > 0
        }

        contentItem: Item {
            Row {
                id: btnRow
                anchors.centerIn: parent
                spacing: 8
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: btn.symbol
                    iconSize: 20
                    fill: btn.hovered ? 1 : 0
                    color: btn.colContent
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: btn.label.length > 0
                    text: btn.label
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.Medium
                    color: btn.colContent
                }
            }
        }
    }
}
