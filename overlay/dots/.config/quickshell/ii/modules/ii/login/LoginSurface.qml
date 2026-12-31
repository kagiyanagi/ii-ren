pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.panels.lock
import qs.modules.common.widgets
import qs.modules.ii.lock
import qs.modules.ii.oledSaver
import qs.services
import "../../common/functions/aod.js" as Aod
import "../../common/functions/lock_islands.js" as LockIslands

/**
 * The lock screen before anyone is in: the same clock, tiles, field and islands in the same
 * places (LockSurface.qml), with who logs in, into what and on which keyboard in place of what
 * only a session has. Drawn by SDDM (login/Main.qml) and, still, by Settings.
 */
MouseArea {
    id: root

    required property LoginContext context
    required property LoginRest rest
    // The lock's settings, or a set of the same form (LoginLook.qml).
    property var look: Config.options.lock
    // Off for a screen that only shows the time.
    property bool withForm: true
    property bool interactive: true
    // The wallpaper's subject, to stand in front of what `behindSubject` names.
    property Component subject: null
    readonly property QtObject backend: root.context.backend
    readonly property var layoutConf: root.look.layout
    readonly property bool leaving: root.context.accepted || root.shuttingDown
    // Off or restarting: the lights go out until the power does.
    property bool shuttingDown: false

    enabled: root.interactive
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    onPressed: root.focusField()

    // ── At rest ─────────────────────────────────────────────────────────────
    // As the lock does it: islands slide off, all else fades, and the clock stays unless the
    // Always On Display has one of its own.
    readonly property real away: root.rest.progress
    // The wallpaper's glass ball is behind it, and somebody looks.
    property bool ball: false
    property bool seen: true
    readonly property bool ownClock: root.rest.conf.clockStyle !== "widgets"
    // The ball stands where the clock's lower half is: the clock moves up off it.
    readonly property real clockLeft: root.pieceX("clock", clock.width, root.clockX - clock.width / 2)
    readonly property real clockTop: root.pieceY("clock", clock.height, root.clockY, false)
    readonly property real clockLift: {
        // Asked before the clock is laid out, its size would change under the question.
        if (root.away <= 0 || !root.ball || !root.rest.started)
            return 0;
        if (Math.abs(root.clockLeft + clock.width / 2 - root.width / 2) > Math.min(root.width, root.height) * Aod.BALL_RADIUS + clock.width / 2)
            return 0;
        return Math.max(0, Math.min(root.clockTop + clock.height + 24 - Aod.ballTop(root.width, root.height), root.clockTop - root.edgeMargin));
    }
    function slide(item: Item): real {
        return (root.height - item.y + 20) * root.away;
    }
    Connections {
        target: root.rest
        function onRestingChanged(): void {
            Aod.resetMotion();
            if (!root.interactive)
                return;
            if (root.rest.resting) {
                root.closeMenus();
                root.forceActiveFocus();
            } else {
                root.focusField();
            }
        }
    }
    // Whatever changes by a hand on it.
    readonly property var touched: [root.context.currentText, root.Window.activeFocusItem, people.cursor, layoutMenu.cursor, sessionMenu.cursor]
    onTouchedChanged: root.rest.stir()
    HoverHandler {
        id: hand
    }
    // The handler's `point` changes with every frame drawn under a still pointer.
    readonly property point handAt: hand.point.position
    onHandAtChanged: root.rest.stir()

    // ── Where things stand (LockSurface's own sums) ─────────────────────────
    readonly property bool fieldUnderClock: root.layoutConf.field !== "bottom"
    readonly property bool oneColumn: root.width < 1200 || root.width < root.height
    readonly property real edgeMargin: 32
    readonly property real islandHeight: 56
    readonly property bool mirrored: String(root.look.notifications.position).endsWith("left")
    readonly property real clockSideX: root.oneColumn ? root.width / 2 : root.width * (root.mirrored ? 0.6875 : 0.3125)
    property real splitProgress: root.layoutConf.clock === "side" ? 1 : 0
    Behavior on splitProgress {
        enabled: !root.glide
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }
    readonly property real clockX: root.width / 2 + (root.clockSideX - root.width / 2) * root.splitProgress
    readonly property real tilesHeight: tiles.implicitHeight > 0 ? tiles.implicitHeight + 32 : 0
    readonly property real fieldSlot: root.fieldUnderClock ? 52 + root.islandHeight + 60 : 0
    readonly property real clockBlockHeight: clock.implicitHeight + root.tilesHeight + root.fieldSlot
    readonly property real clockY: {
        const room = Math.max(0, (root.height - root.clockBlockHeight) / 2 - root.edgeMargin);
        const middle = (root.height - root.clockBlockHeight) / 2 + room * Math.max(-1, Math.min(1, root.layoutConf.vertical));
        const top = root.oneColumn ? middle + (root.height * 0.1 - middle) * root.splitProgress : middle;
        const lowest = root.height - root.bottomLift - root.clockBlockHeight + (root.fieldUnderClock ? 60 : -root.islandHeight) - 20;
        return root.keyboardShown || !root.fieldUnderClock ? Math.min(top, lowest) : top;
    }
    property real bottomLift: root.keyboardShown ? keyboard.height + 32 : root.edgeMargin
    Behavior on bottomLift {
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }

    // Pieces put somewhere by hand: shares of the room beside each, as on the lock.
    readonly property var places: {
        const places = {};
        for (const place of Array.from(root.layoutConf.places))
            places[place.id] = place;
        return places;
    }
    readonly property var pieces: ({ "clock": clock, "tiles": tiles, "field": field, "left": leftIsland, "right": rightIsland })
    readonly property list<string> underClock: root.fieldUnderClock ? ["tiles", "field"] : ["tiles"]
    readonly property real columnX: root.places.clock ? root.places.clock.x * (root.width - clock.width) + clock.width / 2 : root.clockX
    readonly property real columnTop: root.places.clock ? root.places.clock.y * (root.height - clock.height) : root.clockY
    function hangY(drop: real, height: real): real {
        const under = root.columnTop + clock.implicitHeight + drop;
        return !root.places.clock || under + height <= root.height - root.edgeMargin ? under
            : Math.max(root.edgeMargin, root.columnTop - drop - height);
    }
    function hangX(width: real): real {
        const own = root.columnX - width / 2;
        return root.places.clock ? Math.max(root.edgeMargin, Math.min(own, root.width - width - root.edgeMargin)) : own;
    }
    property string heldPiece: ""
    property real heldX: 0
    property real heldY: 0
    // In Settings a piece put back travels; dragged, or on the real thing, never.
    property bool glide: false
    function pieceX(id: string, width: real, own: real): real {
        return root.heldPiece === id ? root.heldX : root.places[id] ? root.places[id].x * (root.width - width) : own;
    }
    function pieceY(id: string, height: real, own: real, lifted: bool): real {
        return root.heldPiece === id ? root.heldY : !root.places[id] ? own
            : Math.min(root.places[id].y * (root.height - height), root.height - height - (lifted ? root.bottomLift - root.edgeMargin : 0));
    }
    function behindSubject(id: string): bool {
        return root.subject !== null && Array.from(root.look.depth.behindSubject).includes(id);
    }
    component Glide: NumberAnimation {
        duration: Appearance.animation.elementMove.duration
        easing.type: Appearance.animation.elementMove.type
        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
    }

    // ── What the islands hold, in the user's order ──────────────────────────
    // The avatar has the fingerprint's place in the stored lists: both are who you are.
    readonly property var leftItems: ["battery", "capsLock", "keyboardLayout", "session"]
    readonly property var mainOrder: LockIslands.orderedItems(root.look.islands.main, LockIslands.MAIN_DEFAULT)
    readonly property var leftOrder: LockIslands.orderedItems(root.look.islands.left, root.leftItems)
    readonly property var rightOrder: LockIslands.orderedItems(root.look.islands.right, LockIslands.RIGHT_DEFAULT)
    function hidden(id: string): bool {
        return Array.from(root.look.islands.hidden).includes(id);
    }
    function order(items: var, ids: var): void {
        for (const id of ids) {
            const item = items[id];
            const island = item.parent;
            item.parent = null;
            item.parent = island;
        }
    }
    onMainOrderChanged: root.order({ "fingerprint": who, "password": input, "confirm": confirm }, root.mainOrder)
    onLeftOrderChanged: root.order({ "battery": battery, "capsLock": capsLock, "keyboardLayout": layoutButton, "session": sessionButton }, root.leftOrder)
    onRightOrderChanged: root.order({ "sleep": sleepButton, "power": powerButton, "reboot": rebootButton }, root.rightOrder)

    // ── Coming and going ────────────────────────────────────────────────────
    property real toolbarScale: 0.9
    // Not quite 0, for the first picture to have every glyph and shader in it.
    property real toolbarOpacity: 0.004
    property real dimProgress: 0
    Behavior on dimProgress {
        animation: Appearance.animation.elementMoveSlow.numberAnimation.createObject(this)
    }
    Behavior on toolbarScale {
        NumberAnimation {
            duration: Appearance.animation.elementMove.duration
            easing.type: Appearance.animation.elementMove.type
            easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
        }
    }
    Behavior on toolbarOpacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    property bool drawn: false
    function enter(): void {
        root.drawn = true;
        root.dimProgress = 1;
        root.toolbarScale = 1;
        root.toolbarOpacity = 1;
    }
    Connections {
        target: root.drawn ? null : root.Window.window
        function onFrameSwapped(): void {
            root.enter();
        }
    }
    function shutDown(action: var): void {
        root.closeMenus();
        root.shuttingDown = true;
        root.toolbarOpacity = 0;
        // The field is shut by now, and a key has to find someone to wake.
        root.forceActiveFocus();
        action();
        stillHere.restart();
    }
    // Refused, or held up by another program: the way in comes back.
    Timer {
        id: stillHere
        interval: 15000
        onTriggered: root.wake()
    }
    function wake(): void {
        if (!root.shuttingDown)
            return;
        stillHere.stop();
        root.shuttingDown = false;
        root.toolbarOpacity = 1;
        root.focusField();
    }

    function fieldCentre(): point {
        return root.withForm ? field.mapToItem(root, field.width / 2, field.height / 2) : Qt.point(root.width / 2, root.height / 2);
    }
    function focusField(): void {
        if (root.interactive && root.withForm && !root.rest.resting)
            input.forceActiveFocus();
    }
    Component.onCompleted: {
        root.mainOrderChanged();
        root.leftOrderChanged();
        root.rightOrderChanged();
        root.focusField();
    }
    Connections {
        target: root.context
        function onShouldFocus(): void {
            root.focusField();
        }
        function onRefused(): void {
            shake.restart();
        }
    }

    // ── Keys ────────────────────────────────────────────────────────────────
    // A letter typed with a button in focus is still the password's.
    Keys.onPressed: event => {
        const typed = event.text > " " && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier));
        if (root.shuttingDown) {
            root.wake();
        } else if (root.rest.resting) {
            if (!Aod.keyWakes(event.key))
                return;
            root.rest.wake();
            // The first letter counts. Space and Enter only wake.
            if (typed && root.withForm)
                input.insert(input.length, event.text);
        } else if (!root.withForm) {
            root.rest.wake();
        } else if (event.key === Qt.Key_Escape) {
            root.context.back();
            root.focusField();
        } else if (!input.activeFocus && (typed || event.text === " ")) {
            root.focusField();
            input.insert(input.length, event.text);
        } else {
            return;
        }
        event.accepted = true;
    }

    // ── The picture ─────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        color: Appearance.m3colors.m3scrim
        opacity: root.look.dim * root.dimProgress * (1 - root.away)
        visible: opacity > 0
    }

    Item {
        id: stack
        anchors.fill: parent
    }
    Loader {
        parent: stack
        z: 1
        anchors.fill: parent
        sourceComponent: root.subject
        opacity: root.toolbarOpacity * root.look.depth.opacity * (1 - root.away)
        visible: opacity > 0
    }

    LockClock {
        id: clock
        parent: stack
        z: root.behindSubject("clock") ? 0 : 2
        linesHost: root.behindSubject("clock") ? clockWords : null
        look: root.look
        widgets: false
        x: root.clockLeft + root.rest.shiftX * root.away
        y: root.clockTop + (root.rest.shiftY - root.clockLift) * root.away
        Behavior on x { enabled: root.glide; Glide {} }
        Behavior on y { enabled: root.glide; Glide {} }
        clockSize: Math.round(Math.min(root.height * 208 / 1080, (root.oneColumn ? root.width : root.width * 0.6) / 3))
        maximumWidth: root.width * (root.oneColumn || root.layoutConf.clock !== "side" ? 0.9 : 0.56)
        maximumHeight: root.height - 2 * root.edgeMargin - root.tilesHeight - root.fieldSlot
        // Nothing until a forecast has come.
        showWeather: root.look.showWeather && (Weather.data?.wDesc ?? "") !== "" && !root.hidden("weather")
        crisp: root.interactive
        still: root.rest.resting
        scale: root.toolbarScale
        opacity: root.toolbarOpacity * (root.ownClock ? 1 - root.away : 1)
    }
    Item {
        id: clockWords
        parent: stack
        z: 2
        x: clock.x
        y: clock.y
        width: clock.width
        height: clock.height
        scale: clock.scale
        opacity: clock.opacity
    }

    LockWidgets {
        id: tiles
        parent: stack
        z: root.behindSubject("tiles") ? 0 : 2
        look: root.look
        login: true
        usable: false
        x: root.pieceX("tiles", width, root.hangX(width))
        y: root.pieceY("tiles", height, root.hangY(clock.implicitHeight > 0 ? 32 : 0, height), false)
        Behavior on x { enabled: root.glide; Glide {} }
        Behavior on y { enabled: root.glide; Glide {} }
        maximumWidth: Math.min(root.width - 2 * root.edgeMargin, root.width * (root.oneColumn ? 0.9 : 0.42))
        scale: root.toolbarScale
        opacity: root.toolbarOpacity * (1 - root.away)
    }

    // ── The field ───────────────────────────────────────────────────────────
    Toolbar {
        id: field
        parent: stack
        z: 4
        visible: root.withForm
        padding: 8
        width: Math.min(root.width - 2 * root.edgeMargin, Math.max(implicitWidth, root.layoutConf.fieldWidth))
        height: root.islandHeight
        x: root.pieceX("field", width, root.fieldUnderClock ? root.hangX(width) : (root.width - width) / 2)
        y: root.pieceY("field", height, root.fieldUnderClock ? root.hangY((root.places.clock && root.places.tiles ? 0 : root.tilesHeight) + 52, height)
            : root.height - height - root.bottomLift, true)
        Behavior on x { enabled: root.glide; Glide {} }
        Behavior on y { enabled: root.glide; Glide {} }
        scale: root.toolbarScale
        opacity: root.toolbarOpacity * (1 - root.away)
        transform: Translate {
            y: root.fieldUnderClock || root.places.field ? 0 : root.slide(field)
        }

        RippleButton {
            id: who
            Layout.fillHeight: true
            Layout.preferredWidth: root.context.canChoose ? height + 20 : height
            buttonRadius: Appearance.rounding.full
            padding: 0
            enabled: !root.context.busy
            focusPolicy: root.context.canChoose ? Qt.TabFocus : Qt.NoFocus
            pointingHandCursor: root.context.canChoose
            hoverEnabled: root.interactive
            rippleEnabled: root.context.canChoose
            colBackground: root.context.canChoose ? Appearance.colors.colSecondaryContainer : "transparent"
            colBackgroundHover: root.context.canChoose ? Appearance.colors.colSecondaryContainerHover : "transparent"
            colRipple: Appearance.colors.colSecondaryContainerActive
            colStateLayer: Appearance.colors.colOnSecondaryContainer
            onClicked: if (root.context.canChoose)
                root.openMenu(people, who)

            contentItem: Item {
                LoginAvatar {
                    id: face
                    anchors.verticalCenter: parent.verticalCenter
                    x: (who.height - width) / 2
                    width: who.height - (root.context.canChoose ? 6 : 2)
                    height: width
                    visible: !root.context.askingName
                    person: root.context.user
                }
                MaterialSymbol {
                    anchors.centerIn: face
                    visible: root.context.askingName
                    text: "person"
                    fill: 1
                    iconSize: Appearance.font.pixelSize.huge
                    color: Appearance.colors.colOnSurfaceVariant
                }
                MaterialSymbol {
                    anchors {
                        verticalCenter: parent.verticalCenter
                        right: parent.right
                        rightMargin: 4
                    }
                    visible: root.context.canChoose
                    text: "arrow_drop_down"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colOnSecondaryContainer
                }
            }
            Tip {
                text: root.context.user.realName || root.context.user.name || ""
                shown: who.hovered && !root.context.askingName && !people.shown
            }
        }

        ToolbarTextField {
            id: input
            readonly property bool asName: root.context.askingName
            readonly property bool shapes: root.look.materialShapeChars && !input.asName
            readonly property string name: root.context.user.realName || root.context.user.name || ""

            Layout.fillWidth: true
            // It names what Enter will do.
            placeholderText: input.asName ? Translation.tr("User name")
                : root.layoutConf.placeholder !== "" ? root.layoutConf.placeholder
                : input.name !== "" ? Translation.tr("Password for %1").arg(input.name) : Translation.tr("Enter password")
            clip: true
            colBackground: "transparent"
            font.pixelSize: Appearance.font.pixelSize.small
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, input.shapes ? 1 : 0)
            selectedTextColor: input.shapes ? "transparent" : Appearance.colors.colOnSecondaryContainer
            selectionColor: input.shapes ? "transparent" : Appearance.colors.colSecondaryContainer

            enabled: !root.context.busy && !root.leaving
            readOnly: !root.interactive
            echoMode: input.asName ? TextInput.Normal : TextInput.Password
            inputMethodHints: input.asName ? Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase : Qt.ImhSensitiveData
            onTextChanged: root.context.currentText = input.text
            onAccepted: root.context.submit()
            Keys.onPressed: event => {
                root.context.resetClearTimer();
                event.accepted = false;
            }
            Connections {
                target: root.context
                function onCurrentTextChanged(): void {
                    input.text = root.context.currentText;
                }
            }

            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: input.width - 8
                    height: input.height
                    radius: height / 2
                }
            }
            ErrorShakeAnimation {
                id: shake
                target: input
            }
            Loader {
                active: input.shapes
                anchors {
                    fill: parent
                    leftMargin: input.padding
                    rightMargin: input.padding
                }
                sourceComponent: PasswordChars {
                    length: root.context.currentText.length
                    selectionStart: input.selectionStart
                    selectionEnd: input.selectionEnd
                    cursorPosition: input.cursorPosition
                }
            }
        }

        ToolbarButton {
            id: confirm
            implicitWidth: height
            toggled: true
            focusPolicy: Qt.TabFocus
            enabled: !root.context.busy && !root.leaving && !(root.context.askingName && root.context.currentText.trim() === "")
            colBackgroundToggled: Appearance.colors.colPrimary
            onClicked: root.context.submit()
            // The check takes a moment: a wrong password is answered late on purpose.
            contentItem: Item {
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "arrow_right_alt"
                    iconSize: 24
                    color: Appearance.colors.colOnPrimary
                }
            }
        }
    }

    LockMessage {
        parent: stack
        z: 5
        readonly property bool under: root.places.field !== undefined || root.heldPiece === "field"
            ? field.y + field.height + root.bottomLift + 60 < root.height : root.fieldUnderClock
        x: Math.max(root.edgeMargin, Math.min(root.width - width - root.edgeMargin, field.x + (field.width - width) / 2))
        y: under ? field.y + field.height + 12 : field.y - height - 12
        transformOrigin: under ? Item.Top : Item.Bottom
        maximumWidth: Math.min(480, root.width - 2 * root.edgeMargin)
        message: root.withForm && root.interactive && !root.leaving && !root.rest.resting ? root.context.message : ""
    }

    // ── The islands ─────────────────────────────────────────────────────────
    // Whether a piece shows is its `wanted`. Its `visible`, and the island's own width, tell
    // nothing while the island is hidden: a layout does not hear from what is in it then.
    Toolbar {
        id: leftIsland
        parent: stack
        z: root.behindSubject("left") ? 0 : 4
        padding: 8
        height: root.islandHeight
        x: root.pieceX("left", width, root.edgeMargin)
        y: root.pieceY("left", height, root.height - height - root.bottomLift, true)
        Behavior on x { enabled: root.glide; Glide {} }
        Behavior on y { enabled: root.glide; Glide {} }
        scale: root.toolbarScale
        opacity: root.toolbarOpacity * (root.places.left ? 1 - root.away : 1)
        transform: Translate {
            y: root.places.left ? 0 : root.slide(leftIsland)
        }
        visible: root.withForm && [battery, capsLock, layoutButton, sessionButton, keyboardButton].some(item => item.wanted)

        LoginBattery {
            id: battery
            readonly property bool wanted: Battery.available && !root.hidden("battery")
            visible: wanted
            showNote: root.look.showChargingInfo
        }
        ToolbarButton {
            id: capsLock
            readonly property bool on: root.backend.capsLock && !root.hidden("capsLock")
            readonly property bool wanted: capsLock.on || Layout.preferredWidth > 0
            Layout.preferredWidth: capsLock.on ? 56 : 0
            visible: Layout.preferredWidth > 0
            clip: true
            focusPolicy: Qt.NoFocus
            hoverEnabled: false
            rippleEnabled: false
            pointingHandCursor: false
            colBackground: Appearance.colors.colSecondaryContainer
            Behavior on Layout.preferredWidth {
                animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
            }
            contentItem: Item {
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "keyboard_capslock"
                    fill: 1
                    iconSize: 22
                    color: Appearance.colors.colOnSecondaryContainer
                }
            }
        }
        ChoiceButton {
            id: layoutButton
            wanted: root.backend.layouts.length > 1 && !root.hidden("keyboardLayout")
            symbol: "keyboard"
            label: String(root.backend.layouts[root.backend.layout]?.short ?? "").toUpperCase()
            menu: layoutMenu
            tip: Translation.tr("Keyboard layout")
        }
        ChoiceButton {
            id: sessionButton
            wanted: root.backend.sessions.length > 1 && !root.hidden("session")
            symbol: "desktop_windows"
            label: root.backend.sessions[root.backend.session] ?? ""
            menu: sessionMenu
            tip: Translation.tr("Session")
        }
        IconToolbarButton {
            id: keyboardButton
            readonly property bool wanted: root.keyboardAvailable
            visible: wanted
            focusPolicy: Qt.TabFocus
            toggled: root.keyboardShown
            text: root.keyboardShown ? "keyboard_hide" : "keyboard"
            onClicked: root.keyboardOpen = !root.keyboardOpen
        }
    }

    Toolbar {
        id: rightIsland
        parent: stack
        z: root.behindSubject("right") ? 0 : 4
        padding: 8
        height: root.islandHeight
        x: root.pieceX("right", width, root.width - width - root.edgeMargin)
        y: root.pieceY("right", height, root.height - height - root.bottomLift, true)
        Behavior on x { enabled: root.glide; Glide {} }
        Behavior on y { enabled: root.glide; Glide {} }
        scale: root.toolbarScale
        opacity: root.toolbarOpacity * (root.places.right ? 1 - root.away : 1)
        transform: Translate {
            y: root.places.right ? 0 : root.slide(rightIsland)
        }
        visible: root.withForm && [sleepButton, powerButton, rebootButton].some(item => item.wanted)

        PowerButton {
            id: sleepButton
            wanted: root.backend.canSleep && !root.hidden("sleep")
            text: "dark_mode"
            tip: Translation.tr("Sleep")
            onClicked: root.backend.sleep()
        }
        PowerButton {
            id: powerButton
            wanted: root.backend.canPowerOff && !root.hidden("power")
            text: "power_settings_new"
            tip: Translation.tr("Shutdown")
            onClicked: root.shutDown(root.backend.powerOff)
        }
        PowerButton {
            id: rebootButton
            wanted: root.backend.canReboot && !root.hidden("reboot")
            text: "restart_alt"
            tip: Translation.tr("Reboot")
            onClicked: root.shutDown(root.backend.reboot)
        }
    }

    component Tip: StyledToolTipContent {
        anchors {
            bottom: parent.top
            bottomMargin: 16
            horizontalCenter: parent.horizontalCenter
        }
        z: 100
    }
    component PowerButton: IconToolbarButton {
        id: power
        property string tip
        property bool wanted: false
        visible: power.wanted
        focusPolicy: Qt.TabFocus
        enabled: root.interactive && !root.leaving
        opacity: 1
        iconFill: true
        colBackground: "transparent"
        colStateLayer: Appearance.colors.colOnSurfaceVariant
        colText: Appearance.colors.colOnSurfaceVariant
        Tip {
            text: power.tip
            shown: power.hovered
        }
    }
    component ChoiceButton: ToolbarButton {
        id: choice
        property bool wanted: false
        visible: choice.wanted
        property string symbol
        property string label
        property string tip
        property LoginMenu menu
        focusPolicy: Qt.TabFocus
        implicitWidth: choiceRow.implicitWidth + 24
        Behavior on implicitWidth {
            enabled: choice.width > 0
            animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
        }
        colBackground: Appearance.colors.colSecondaryContainer
        colBackgroundHover: Appearance.colors.colSecondaryContainerHover
        colRipple: Appearance.colors.colSecondaryContainerActive
        colStateLayer: Appearance.colors.colOnSecondaryContainer
        onClicked: root.openMenu(choice.menu, choice)
        contentItem: Item {
            Row {
                id: choiceRow
                anchors.centerIn: parent
                spacing: 8
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: choice.symbol
                    fill: 1
                    iconSize: 18
                    color: Appearance.colors.colOnSecondaryContainer
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 200)
                    text: choice.label
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnSecondaryContainer
                }
            }
        }
        Tip {
            text: choice.tip
            shown: choice.hovered && !choice.menu.shown
        }
    }

    // ── The menus ───────────────────────────────────────────────────────────
    function openMenu(menu: LoginMenu, opener: Item): void {
        if (!root.interactive)
            return;
        for (const other of [people, layoutMenu, sessionMenu])
            if (other !== menu)
                other.close();
        menu.toggle(opener);
    }
    function closeMenus(): void {
        for (const menu of [people, layoutMenu, sessionMenu])
            menu.close();
    }
    // A press beside a menu only closes it.
    MouseArea {
        anchors.fill: parent
        z: 9
        visible: people.shown || layoutMenu.shown || sessionMenu.shown
        onPressed: root.closeMenus()
    }
    LoginMenu {
        id: people
        z: 10
        readonly property bool other: !root.backend.allUsers
        entries: root.context.users.map(user => ({
            "title": user.realName || user.name,
            "person": user,
            "picture": avatar,
            "chosen": !root.context.byName && user.name === root.context.user.name
        })).concat(people.other ? [{ "title": Translation.tr("Another user"), "symbol": "person_add", "chosen": root.context.byName }] : [])
        onPicked: index => index < root.context.users.length ? root.context.choose(root.context.users[index].name) : root.context.chooseByName()
        onDone: root.focusField()
        Component {
            id: avatar
            LoginAvatar {}
        }
    }
    LoginMenu {
        id: layoutMenu
        z: 10
        entries: root.backend.layouts.map((layout, index) => ({
            "title": layout.long || layout.short,
            "note": layout.long ? layout.short.toUpperCase() : "",
            "chosen": index === root.backend.layout
        }))
        onPicked: index => root.backend.layout = index
        onDone: root.focusField()
    }
    LoginMenu {
        id: sessionMenu
        z: 10
        entries: root.backend.sessions.map((session, index) => ({ "title": session, "chosen": index === root.backend.session }))
        onPicked: index => root.backend.session = index
        onDone: root.focusField()
    }

    // ── The keyboard drawn on the screen ────────────────────────────────────
    readonly property bool keyboardAvailable: root.withForm && root.interactive && (root.look.touchKeyboard.show === "always"
        || (root.look.touchKeyboard.show === "auto" && PanelFamily.touchFirst))
    property bool keyboardOpen: true
    readonly property bool keyboardShown: root.keyboardAvailable && root.keyboardOpen && !root.leaving
    Loader {
        id: keyboard
        active: root.keyboardAvailable
        visible: opacity > 0
        z: 6
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            bottomMargin: 12
        }
        // Explicit: anchored on three sides it has no height of its own, which bottomLift reads.
        height: keyboard.item?.implicitHeight ?? 0
        transform: Translate {
            y: root.slide(keyboard)
        }
        opacity: root.keyboardShown ? 1 : 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        sourceComponent: LockTouchKeyboard {
            context: root.context
            shown: root.keyboardShown
            // A name is letters whatever the password is.
            mode: root.context.askingName ? "text" : root.look.touchKeyboard.mode
            onSubmitRequested: root.context.submit()
            onCollapseRequested: root.keyboardOpen = false
        }
    }

    // The Always On Display's own clock, and over it all what a press or a moved mouse wakes.
    Loader {
        anchors.fill: parent
        z: 15
        active: root.ownClock && root.away > 0
        sourceComponent: AodClockFace {
            style: root.rest.conf.clockStyle
            look: root.look
            signedIn: false
            notificationCount: -1
            lens: root.ball
            shiftX: root.rest.shiftX
            shiftY: root.rest.shiftY
            running: root.rest.resting && root.seen
            opacity: root.away
        }
    }
    MouseArea {
        id: catcher
        anchors.fill: parent
        z: 16
        visible: root.interactive && root.rest.resting
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        property bool pointer: false
        // None while it waits: only an item's first cursor reaches a pointer that lies still.
        cursorShape: !catcher.visible ? undefined : catcher.pointer ? Qt.ArrowCursor : Qt.BlankCursor
        onVisibleChanged: catcher.pointer = false
        onPositionChanged: mouse => {
            catcher.pointer = true;
            unmoved.restart();
            if (Aod.registerMouseMove(Screen.name, mouse.x, mouse.y))
                root.rest.wake();
        }
        onPressed: root.rest.wake()
        Timer {
            id: unmoved
            interval: root.rest.conf.cursorHideDelay * 1000
            onTriggered: catcher.pointer = false
        }
    }

    // Off and restart: dark until the power goes. A touch brings the screen back.
    Rectangle {
        anchors.fill: parent
        z: 20
        color: Appearance.m3colors.m3scrim
        opacity: root.shuttingDown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveSlow.numberAnimation.createObject(this)
        }
        MouseArea {
            anchors.fill: parent
            enabled: root.shuttingDown
            cursorShape: Qt.BlankCursor
            onPressed: root.wake()
        }
    }
}
