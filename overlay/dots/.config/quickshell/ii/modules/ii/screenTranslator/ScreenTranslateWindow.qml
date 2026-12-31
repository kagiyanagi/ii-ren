pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.utils
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.agent
import qs.modules.ii.sidebarPolicies.translator

/**
 * The screen translator: the screen held still, each text on it replaced by its translation
 * where it stands, and one toolbar for the languages and the services. A press on a
 * translation opens it; the wheel zooms. ScreenTranslator's Loader owns the window.
 */
PanelWindow {
    id: root

    property bool open: true
    signal dismiss()
    /** The window's last frame has faded and it can go. */
    signal fadedOut()

    onOpenChanged: {
        if (root.open)
            return;
        languagePopover.close();
        servicesPopover.close();
        blockPopover.close();
        TranslatorService.stopSpeaking();
        // Never shown, or nothing left to fade: done now.
        if (!root.visible || content.opacity === 0)
            root.fadedOut();
    }

    visible: false
    color: "transparent"
    WlrLayershell.namespace: "quickshell:screenTranslator"
    WlrLayershell.layer: WlrLayer.Overlay
    // On its way out it is only something to look at, or the screen under it would be dead.
    WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: root.open ? null : nothing
    exclusionMode: ExclusionMode.Ignore
    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }
    Region { id: nothing }

    readonly property string picture: `${Directories.screenshotTemp}/screenTranslator-${root.screen.name}.ppm`
    /** What a dock or a bottom bar takes, which the held picture still shows. */
    readonly property real reservedBottom: HyprlandData.monitors.find(m => m.name === root.screen.name)?.reserved?.[3] ?? 0
    property bool original: false

    TempScreenshotProcess {
        screen: root.screen
        screenshotPath: root.picture
        format: "ppm" // no compression to wait for; only Qt and the helper read it
        onExited: code => {
            if (!root.open)
                return;
            if (code === 0)
                frame.source = `file://${root.picture}`;
            else
                root.dismiss();
        }
    }
    // A picture of everything on screen does not stay behind.
    Component.onDestruction: {
        session.stop();
        Quickshell.execDetached(["rm", "-f", root.picture]);
    }

    ScreenTranslationSession {
        id: session
    }

    // Never below 1 and never off an edge: the picture is the whole screen.
    property real zoom: 1
    property real panX: 0
    property real panY: 0
    function place(x: real, y: real, zoom: real): void {
        root.zoom = zoom;
        root.panX = Math.min(0, Math.max(root.width * (1 - zoom), x));
        root.panY = Math.min(0, Math.max(root.height * (1 - zoom), y));
    }

    function copyAll(): void {
        Quickshell.clipboardText = session.blocks.map(block => block.translated).join("\n");
    }

    Item {
        id: content
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.dismiss()

        property var fadeSpec: Appearance.animation.elementMoveFast
        opacity: {
            content.fadeSpec = root.open ? Appearance.animation.elementMoveFast : Appearance.animation.elementMoveExit;
            return root.visible && root.open ? 1 : 0;
        }
        Behavior on opacity {
            NumberAnimation {
                duration: content.fadeSpec.duration
                easing.type: content.fadeSpec.type
                easing.bezierCurve: content.fadeSpec.bezierCurve
            }
        }
        onOpacityChanged: if (content.opacity === 0 && !root.open) root.fadedOut()

        MouseArea {
            id: hand
            anchors.fill: parent
            hoverEnabled: true
            property real lastX: 0
            property real lastY: 0
            property real startX: 0
            property real startY: 0
            property bool moved: false
            /** The translation under the pointer. */
            property ScreenTranslatorBlock over: null

            cursorShape: over !== null && !(pressed && moved) ? Qt.PointingHandCursor
                : root.zoom > 1 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor

            function look(x: real, y: real): void {
                const at = hand.mapToItem(translations, x, y);
                hand.over = translations.enabled ? translations.childAt(at.x, at.y) as ScreenTranslatorBlock : null;
            }
            onPressed: mouse => {
                look(mouse.x, mouse.y);
                lastX = startX = mouse.x;
                lastY = startY = mouse.y;
                moved = false;
            }
            onPositionChanged: mouse => {
                if (!pressed) {
                    look(mouse.x, mouse.y);
                    return;
                }
                if (!moved && Math.hypot(mouse.x - startX, mouse.y - startY) < Qt.styleHints.startDragDistance)
                    return;
                moved = true;
                root.place(root.panX + mouse.x - lastX, root.panY + mouse.y - lastY, root.zoom);
                lastX = mouse.x;
                lastY = mouse.y;
            }
            onExited: over = null
            onClicked: {
                if (moved || over === null)
                    return;
                blockPopover.block = over.block;
                blockPopover.opensUp = over.mapToItem(content, 0, over.height / 2).y > content.height / 2;
                blockPopover.toggle(over);
            }
            // By the delta: a notch is 120, and a touchpad sends a stream of small ones.
            onWheel: event => {
                const zoom = Math.min(Math.max(1, root.zoom * Math.pow(1.1, event.angleDelta.y / 120)), 5);
                root.place(event.x - (event.x - root.panX) * zoom / root.zoom, event.y - (event.y - root.panY) * zoom / root.zoom, zoom);
            }
        }

        Item {
            id: page
            width: parent.width
            height: parent.height
            x: root.panX
            y: root.panY
            scale: root.zoom
            transformOrigin: Item.TopLeft

            Image {
                id: frame
                anchors.fill: parent
                cache: false
                asynchronous: true
                onStatusChanged: {
                    if (frame.status === Image.Ready && root.open) {
                        root.visible = true;
                        session.start(root.picture, frame.implicitWidth / root.screen.width); // the window has no size yet
                    } else if (frame.status === Image.Error) {
                        root.dismiss();
                    }
                }
            }

            Item {
                id: translations
                anchors.fill: parent
                enabled: opacity === 1
                opacity: root.original || session.blocks.length === 0 ? 0 : 1
                visible: opacity > 0
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }

                Repeater {
                    model: session.blocks

                    ScreenTranslatorBlock {
                        id: box
                        required property var modelData
                        block: modelData
                        others: session.found
                        area: Qt.size(translations.width, translations.height)
                        hovered: hand.over === box
                        pressed: box.hovered && hand.pressed && !hand.moved
                    }
                }
            }
        }

        // Until there is something to read, the held screen steps back.
        Rectangle {
            anchors.fill: parent
            color: Appearance.colors.colScrim
            opacity: session.busy && session.blocks.length === 0 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
        }

        ColumnLayout {
            id: chrome
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: root.reservedBottom + ClockStyle.gapHuge
            }
            spacing: ClockStyle.gap

            ScreenTranslatorNotice {
                Layout.alignment: Qt.AlignHCenter
                session: session
                onServicesWanted: id => servicesPopover.show(id)
                onSourceWanted: languagePopover.show(fromPill, false)
            }

            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: ClockStyle.gapSmall

                Toolbar {
                    id: bar

                    component LanguagePill: ToolbarButton {
                        id: pill
                        property string label: ""
                        // Fixed, or every other button moves when the language changes.
                        implicitWidth: 176
                        colBackground: Appearance.colors.colSurfaceContainerHighest
                        colBackgroundHover: Appearance.colors.colSurfaceContainerHighestHover
                        colRipple: Appearance.colors.colSurfaceContainerHighestActive
                        contentItem: StyledText {
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: ClockStyle.gapSmall
                            rightPadding: ClockStyle.gapSmall
                            text: pill.label
                            elide: Text.ElideRight
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnSurface
                        }
                    }

                    LanguagePill {
                        id: fromPill
                        readonly property string heard: root.spoken
                        label: ScreenTranslation.source !== "auto" ? TranslatorService.displayName(ScreenTranslation.source)
                            : heard.length > 0 ? Translation.tr("Detected: %1").arg(TranslatorService.displayName(heard)) : Translation.tr("Detect language")
                        onClicked: languagePopover.show(fromPill, false)
                        StyledToolTip { text: Translation.tr("Translate from") }
                    }
                    Item {
                        implicitWidth: ClockStyle.iconButton
                        Layout.fillHeight: true
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "arrow_forward"
                            iconSize: ClockStyle.iconNormal
                            color: Appearance.colors.colOnSurfaceVariant
                            visible: !session.busy
                        }
                        MaterialLoadingIndicator {
                            anchors.centerIn: parent
                            implicitSize: ClockStyle.iconButton - ClockStyle.gapTiny
                            visible: session.busy
                            loading: session.busy
                        }
                    }
                    LanguagePill {
                        id: toPill
                        label: TranslatorService.displayName(ScreenTranslation.target)
                        onClicked: languagePopover.show(toPill, true)
                        StyledToolTip { text: Translation.tr("Translate into") }
                    }

                    IconToolbarButton {
                        Layout.leftMargin: ClockStyle.gapSmall
                        enabled: session.blocks.length > 0
                        opacity: enabled ? 1 : 0.4
                        text: "visibility"
                        toggled: root.original
                        onClicked: root.original = !root.original
                        StyledToolTip { text: root.original ? Translation.tr("Show the translation") : Translation.tr("Show the original") }
                    }
                    IconToolbarButton {
                        id: copyButton
                        enabled: session.blocks.length > 0
                        opacity: enabled ? 1 : 0.4
                        text: copied.running ? "check" : "content_copy"
                        onClicked: {
                            root.copyAll();
                            copied.restart();
                        }
                        Timer {
                            id: copied
                            interval: 1500
                        }
                        StyledToolTip { text: Translation.tr("Copy every translation") }
                    }
                    IconToolbarButton {
                        id: servicesButton
                        text: "tune"
                        toggled: servicesPopover.shown
                        onClicked: servicesPopover.show("")
                        StyledToolTip { text: Translation.tr("Services: %1, %2").arg(ScreenTranslation.reader.name).arg(ScreenTranslation.engine.name) }
                    }
                }

                ToolbarPairedFab {
                    iconText: "close"
                    onClicked: root.dismiss()
                    StyledToolTip { text: Translation.tr("Close") }
                }
            }
        }

        // ── Popovers ────────────────────────────────────────────────────
        AgentPopover {
            id: languagePopover
            property bool forTarget: false
            opensUp: true
            gap: ClockStyle.gap
            cardWidth: 380
            onDismissed: content.forceActiveFocus()

            function show(from: Item, forTarget: bool): void {
                languagePopover.forTarget = forTarget;
                languagePopover.toggle(from);
            }

            body: Item {
                implicitHeight: 460
                Loader {
                    anchors.fill: parent
                    // Built anew each time: at the current language, with an empty search.
                    active: languagePopover.shown
                    sourceComponent: TranslatorLanguageSheet {
                        hosted: true
                        colPage: Appearance.m3colors.m3surfaceContainerHigh
                        forTarget: languagePopover.forTarget
                        current: languagePopover.forTarget ? ScreenTranslation.target : ScreenTranslation.source
                        detected: root.spoken
                        onPicked: code => {
                            if (languagePopover.forTarget)
                                ScreenTranslation.setTarget(code);
                            else
                                ScreenTranslation.setSource(code);
                            Qt.callLater(languagePopover.close);
                        }
                        onDismissed: Qt.callLater(languagePopover.close)
                    }
                }
            }
        }

        AgentPopover {
            id: servicesPopover
            opensUp: true
            gap: ClockStyle.gap
            cardWidth: 440
            onDismissed: content.forceActiveFocus()

            function show(id: string): void {
                servicesPopover.toggle(servicesButton);
                if (servicesPopover.shown)
                    servicesPopover.bodyItem?.show(id);
            }

            body: ColumnLayout {
                id: services
                spacing: ClockStyle.gapSmall

                function show(id: string): void {
                    readers.show(id);
                    engines.show(id);
                }

                AgentPopoverTitle { text: Translation.tr("Read the screen with") }
                ScreenTranslatorServices {
                    id: readers
                    Layout.fillWidth: true
                    entries: ScreenTranslation.readers
                    chosen: ScreenTranslation.reader.id
                    onPicked: id => {
                        ScreenTranslation.options.reader = id;
                        session.retry();
                    }
                }
                AgentPopoverTitle {
                    Layout.topMargin: ClockStyle.gap
                    text: Translation.tr("Translate with")
                }
                ScreenTranslatorServices {
                    id: engines
                    Layout.fillWidth: true
                    entries: ScreenTranslation.engines
                    chosen: ScreenTranslation.engine.id
                    onPicked: id => {
                        ScreenTranslation.options.engine = id;
                        session.retry();
                    }
                }
            }
        }

        AgentPopover {
            id: blockPopover
            property var block: null
            cardWidth: 400
            padding: ClockStyle.gapLarge
            onDismissed: {
                TranslatorService.stopSpeaking();
                content.forceActiveFocus();
            }
            body: ScreenTranslatorCard {
                block: blockPopover.block
                spoken: root.spoken
            }
        }
    }

    /** The language most of the screen is in, once an engine has said so; "" before. */
    readonly property string spoken: {
        if (ScreenTranslation.source !== "auto")
            return ScreenTranslation.source;
        const count = {};
        for (const block of session.blocks)
            if (block.language)
                count[block.language] = (count[block.language] ?? 0) + block.text.length;
        return Object.keys(count).sort((a, b) => count[b] - count[a])[0] ?? "";
    }
}
