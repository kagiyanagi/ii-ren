pragma ComponentBehavior: Bound

import qs.modules.common
import qs.services
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * The editor's tools, one tab at a time: Trim (exact ends, speed), Crop (shape,
 * rotate, flip) and Export (format and what it costs). Its height never follows
 * the tab: the body scrolls inside the pane, so switching moves nothing (TASTE 4.4).
 */
Rectangle {
    id: root

    required property var editor
    property bool compact: false

    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 16

        ButtonGroup {
            Layout.fillWidth: true
            spacing: 2

            Repeater {
                model: [
                    { icon: "content_cut", label: Translation.tr("Trim") },
                    { icon: "crop", label: Translation.tr("Crop") },
                    { icon: "tune", label: Translation.tr("Export") }
                ]
                delegate: EditorSegment {
                    required property var modelData
                    required property int index
                    leftmost: index === 0
                    rightmost: index === 2
                    toggled: root.editor.tab === index
                    buttonIcon: modelData.icon
                    buttonText: root.compact ? "" : modelData.label
                    onClicked: root.editor.tab = index
                    StyledToolTip {
                        text: parent.modelData.label
                        extraVisibleCondition: root.compact
                    }
                }
            }
        }

        StyledFlickable {
            id: body
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: pages.implicitHeight
            clip: true

            Item {
                id: pages
                width: body.width
                implicitHeight: [trimPage, cropPage, exportPage][root.editor.tab].implicitHeight

                // ── Trim ──
                ColumnLayout {
                    id: trimPage
                    width: parent.width
                    visible: root.editor.tab === 0
                    spacing: 20

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        TimeField {
                            label: Translation.tr("Start")
                            value: root.editor.startTime
                            setIcon: "first_page"
                            setTip: Translation.tr("Start at the playhead (I)")
                            onCommitted: ms => root.editor.setStart(ms)
                            onSetToPlayhead: root.editor.setStart(root.editor.position)
                        }
                        TimeField {
                            label: Translation.tr("End")
                            value: root.editor.effectiveEndTime
                            setIcon: "last_page"
                            setTip: Translation.tr("End at the playhead (O)")
                            onCommitted: ms => root.editor.setEnd(ms)
                            onSetToPlayhead: root.editor.setEnd(root.editor.position)
                        }
                    }

                    Section {
                        title: Translation.tr("Speed")
                        note: Translation.tr("The saved video plays at this speed too")
                        ButtonGroup {
                            Layout.fillWidth: true
                            spacing: 2
                            Repeater {
                                model: [0.5, 1, 1.5, 2]
                                delegate: EditorSegment {
                                    required property real modelData
                                    required property int index
                                    leftmost: index === 0
                                    rightmost: index === 3
                                    toggled: Math.abs(root.editor.playbackRate - modelData) < 0.01
                                    buttonText: `${modelData}×`
                                    onClicked: root.editor.playbackRate = modelData
                                }
                            }
                        }
                    }
                }

                // ── Crop ──
                ColumnLayout {
                    id: cropPage
                    width: parent.width
                    visible: root.editor.tab === 1
                    spacing: 20

                    Section {
                        title: Translation.tr("Aspect ratio")
                        Flow {
                            Layout.fillWidth: true
                            spacing: 8
                            Repeater {
                                model: [
                                    { label: Translation.tr("None"), ratio: 0 },
                                    { label: Translation.tr("Free"), ratio: -1 },
                                    { label: "16:9", ratio: 16 / 9 },
                                    { label: "9:16", ratio: 9 / 16 },
                                    { label: "4:3", ratio: 4 / 3 },
                                    { label: "1:1", ratio: 1 }
                                ]
                                delegate: Chip {
                                    required property var modelData
                                    label: modelData.label
                                    selected: modelData.ratio === 0 ? !root.editor.cropped
                                        : root.editor.cropped && Math.abs(root.editor.cropRatio - modelData.ratio) < 0.001
                                    onClicked: root.editor.applyCropRatio(modelData.ratio)
                                }
                            }
                        }
                    }

                    Section {
                        title: Translation.tr("Rotate and flip")
                        ButtonGroup {
                            Layout.fillWidth: true
                            spacing: 2
                            EditorSegment {
                                leftmost: true
                                buttonIcon: "rotate_left"
                                onClicked: root.editor.rotation = (root.editor.rotation + 270) % 360
                                StyledToolTip { text: Translation.tr("Rotate left") }
                            }
                            EditorSegment {
                                buttonIcon: "rotate_right"
                                onClicked: root.editor.rotation = (root.editor.rotation + 90) % 360
                                StyledToolTip { text: Translation.tr("Rotate right") }
                            }
                            EditorSegment {
                                buttonIcon: "flip"
                                toggled: root.editor.flipHorizontal
                                onClicked: root.editor.flipHorizontal = !root.editor.flipHorizontal
                                StyledToolTip { text: Translation.tr("Flip horizontal") }
                            }
                            EditorSegment {
                                rightmost: true
                                buttonIcon: "flip"
                                iconRotation: 90
                                toggled: root.editor.flipVertical
                                onClicked: root.editor.flipVertical = !root.editor.flipVertical
                                StyledToolTip { text: Translation.tr("Flip vertical") }
                            }
                        }
                    }

                    RippleButton {
                        Layout.alignment: Qt.AlignRight
                        enabled: root.editor.cropped || root.editor.rotation !== 0 || root.editor.flipHorizontal || root.editor.flipVertical
                        implicitHeight: 40
                        implicitWidth: resetText.implicitWidth + 24
                        buttonRadius: Appearance.rounding.full
                        colBackgroundHover: Appearance.colors.colLayer1Hover
                        colRipple: Appearance.colors.colLayer1Active
                        onClicked: root.editor.resetFrame()
                        contentItem: StyledText {
                            id: resetText
                            horizontalAlignment: Text.AlignHCenter
                            text: Translation.tr("Reset")
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            font.variableAxes: Appearance.font.variableAxes.title
                            color: Appearance.colors.colPrimary
                        }
                    }
                }

                // ── Export ──
                ColumnLayout {
                    id: exportPage
                    width: parent.width
                    visible: root.editor.tab === 2
                    spacing: 20

                    Section {
                        title: Translation.tr("Format")
                        ButtonGroup {
                            Layout.fillWidth: true
                            spacing: 2
                            Repeater {
                                model: [
                                    { id: "mp4", label: "MP4" },
                                    { id: "gif", label: "GIF" },
                                    { id: "mp3", label: "MP3" }
                                ]
                                delegate: EditorSegment {
                                    required property var modelData
                                    required property int index
                                    leftmost: index === 0
                                    rightmost: index === 2
                                    toggled: root.editor.exportFormat === modelData.id
                                    buttonText: modelData.label
                                    onClicked: root.editor.exportFormat = modelData.id
                                }
                            }
                        }
                    }

                    // MP4
                    Section {
                        visible: root.editor.exportFormat === "mp4"
                        title: Translation.tr("Quality")
                        value: `${Math.round(root.editor.compressionPercent)}%`
                        StyledSlider {
                            Layout.fillWidth: true
                            from: 10
                            to: 100
                            stepSize: 5
                            value: root.editor.compressionPercent
                            usePercentTooltip: false
                            onMoved: root.editor.compressionPercent = value
                        }
                    }
                    Section {
                        visible: root.editor.exportFormat === "mp4"
                        title: Translation.tr("Resolution")
                        ButtonGroup {
                            Layout.fillWidth: true
                            spacing: 2
                            Repeater {
                                model: [
                                    { id: "original", label: Translation.tr("Original") },
                                    { id: "1080p", label: "1080p" },
                                    { id: "720p", label: "720p" },
                                    { id: "480p", label: "480p" }
                                ]
                                delegate: EditorSegment {
                                    required property var modelData
                                    required property int index
                                    leftmost: index === 0
                                    rightmost: index === 3
                                    toggled: root.editor.outputResolution === modelData.id
                                    buttonText: modelData.label
                                    onClicked: root.editor.outputResolution = modelData.id
                                }
                            }
                        }
                    }
                    SwitchRow {
                        visible: root.editor.exportFormat === "mp4"
                        title: Translation.tr("Keep sound")
                        note: root.editor.muteAudio ? Translation.tr("Saves without sound") : Translation.tr("Saves with the recorded sound")
                        on: !root.editor.muteAudio
                        onFlip: root.editor.muteAudio = !root.editor.muteAudio
                    }

                    // GIF
                    Section {
                        visible: root.editor.exportFormat === "gif"
                        title: Translation.tr("Size")
                        value: `${root.editor.gifWidth()} × ${root.editor.gifHeight()}`
                        ChipFlow {
                            options: [1, 0.75, 0.5, 0.33, 0.25].map(s => ({ label: `${Math.round(s * 100)}%`, value: s }))
                            current: root.editor.gifScale
                            onPicked: v => root.editor.gifScale = v
                        }
                    }
                    Section {
                        visible: root.editor.exportFormat === "gif"
                        title: Translation.tr("Frame rate")
                        ChipFlow {
                            options: [10, 12, 15, 20, 24, 30].map(f => ({ label: `${f} fps`, value: f }))
                            current: root.editor.gifFps
                            onPicked: v => root.editor.gifFps = v
                        }
                    }
                    Section {
                        visible: root.editor.exportFormat === "gif"
                        title: Translation.tr("Colours")
                        ChipFlow {
                            options: [256, 128, 64, 32].map(c => ({ label: `${c}`, value: c }))
                            current: root.editor.gifColors
                            onPicked: v => root.editor.gifColors = v
                        }
                    }
                    Section {
                        visible: root.editor.exportFormat === "gif"
                        title: Translation.tr("Dither")
                        ChipFlow {
                            options: [
                                { label: "Bayer", value: "bayer" },
                                { label: "Floyd–Steinberg", value: "floyd_steinberg" },
                                { label: "Sierra", value: "sierra2_4a" },
                                { label: Translation.tr("None"), value: "none" }
                            ]
                            current: root.editor.gifDither
                            onPicked: v => root.editor.gifDither = v
                        }
                    }

                    // MP3
                    StyledText {
                        visible: root.editor.exportFormat === "mp3"
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: Translation.tr("Saves only the sound, as a 192 kbps MP3.")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnSurfaceVariant
                    }

                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: root.editor.estimateText
                        font.family: Appearance.font.family.numbers
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnSurfaceVariant
                    }
                }
            }
        }
    }

    // A labelled group: title (and a value on the right), an optional note, then its control.
    component Section: ColumnLayout {
        id: section
        property string title
        property string value: ""
        property string note: ""
        default property alias control: holder.data

        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            StyledText {
                Layout.fillWidth: true
                text: section.title
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.variableAxes: Appearance.font.variableAxes.title
                color: Appearance.colors.colOnSurfaceVariant
            }
            StyledText {
                visible: section.value.length > 0
                text: section.value
                font.family: Appearance.font.family.numbers
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colOnSurface
            }
        }
        ColumnLayout {
            id: holder
            Layout.fillWidth: true
            spacing: 0
        }
        StyledText {
            visible: section.note.length > 0
            Layout.fillWidth: true
            Layout.leftMargin: 4
            wrapMode: Text.Wrap
            text: section.note
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnSurfaceVariant
        }
    }

    component Chip: RippleButton {
        id: chip
        property string label
        property bool selected: false

        implicitHeight: 32
        implicitWidth: chipRow.implicitWidth + 24
        buttonRadius: Appearance.rounding.small
        toggled: chip.selected
        colBackground: "transparent"
        colBackgroundHover: Appearance.colors.colLayer1Hover
        colRipple: Appearance.colors.colLayer1Active
        colBackgroundToggled: Appearance.colors.colSecondaryContainer
        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
        colRippleToggled: Appearance.colors.colSecondaryContainerActive

        Rectangle {
            anchors.fill: parent
            radius: chip.buttonRadius
            color: "transparent"
            border.width: chip.selected ? 0 : 1
            border.color: Appearance.colors.colOutlineVariant
        }

        contentItem: Item {
            Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: 6
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: chip.selected
                    text: "check"
                    iconSize: 18
                    color: Appearance.colors.colOnSecondaryContainer
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.label
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: chip.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                }
            }
        }
    }

    component ChipFlow: Flow {
        id: flow
        property var options: []
        property var current
        signal picked(var value)

        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: flow.options
            delegate: Chip {
                required property var modelData
                label: modelData.label
                selected: typeof flow.current === "number" ? Math.abs(flow.current - modelData.value) < 0.001 : flow.current === modelData.value
                onClicked: flow.picked(modelData.value)
            }
        }
    }

    // The row owns the state; the switch only shows it (TASTE 3.1).
    component SwitchRow: RippleButton {
        id: switchRow
        property string title
        property string note
        property bool on
        signal flip()

        Layout.fillWidth: true
        leftPadding: 16
        rightPadding: 12
        topPadding: 12
        bottomPadding: 12
        buttonRadius: Appearance.rounding.normal
        colBackground: Appearance.colors.colLayer2
        colBackgroundHover: Appearance.colors.colLayer2Hover
        colRipple: Appearance.colors.colLayer2Active
        onClicked: switchRow.flip()

        contentItem: RowLayout {
            spacing: 12
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                StyledText {
                    Layout.fillWidth: true
                    text: switchRow.title
                    color: Appearance.colors.colOnLayer2
                }
                StyledText {
                    Layout.fillWidth: true
                    text: switchRow.note
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }
            StyledSwitch {
                checkable: false
                checked: switchRow.on
                onClicked: switchRow.flip()
            }
        }
    }

    component TimeField: RowLayout {
        id: field
        property string label
        property real value
        property string setIcon
        property string setTip
        signal committed(real ms)
        signal setToPlayhead()

        Layout.fillWidth: true
        spacing: 8

        MaterialTextField {
            id: input
            Layout.fillWidth: true
            placeholderText: field.label
            wrapMode: TextEdit.NoWrap
            font.family: Appearance.font.family.numbers
            font.pixelSize: Appearance.font.pixelSize.normal
            text: root.editor.formatTime(field.value)
            selectByMouse: true
            // Commits on Enter or leaving, never per keystroke (TASTE 3.2); then
            // the field goes back to showing the real value.
            onEditingFinished: {
                const ms = root.editor.parseTime(input.text);
                input.error = ms < 0;
                if (ms >= 0)
                    field.committed(ms);
                input.text = Qt.binding(() => root.editor.formatTime(field.value));
            }
            onTextEdited: input.error = false
        }
        RippleButton {
            implicitWidth: 40
            implicitHeight: 40
            buttonRadius: Appearance.rounding.full
            colBackground: Appearance.colors.colLayer2
            colBackgroundHover: Appearance.colors.colLayer2Hover
            colRipple: Appearance.colors.colLayer2Active
            onClicked: field.setToPlayhead()
            StyledToolTip { text: field.setTip }
            contentItem: MaterialSymbol {
                horizontalAlignment: Text.AlignHCenter
                text: field.setIcon
                iconSize: 20
                color: Appearance.colors.colOnLayer2
            }
        }
    }
}
