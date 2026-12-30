pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.clock.components
import qs.modules.ii.sidebarPolicies.transcribe

/**
 * One chat. The row opens it; the bin asks once more on itself first, as a dialog would cost
 * more attention than what it guards.
 */
SpeechChoiceRow {
    id: root

    required property var session
    property bool showSource: false

    signal openRequested()

    // Armed by the first press on the bin; the next press elsewhere or the timer disarms it.
    property bool armed: false

    // A time for the last week, where the header says the day; a date beyond it.
    readonly property string startedText: {
        const stamp = (root.session?.started_at ?? 0) * 1000;
        if (stamp <= 0)
            return "";
        const now = new Date();
        const midnight = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
        return Qt.formatDateTime(new Date(stamp), stamp >= midnight - 6 * 86400000 ? "HH:mm" : "MMM d");
    }

    symbol: "chat_bubble"
    title: (root.session?.title ?? "").length > 0 ? root.session.title : Translation.tr("Untitled")
    summary: {
        const count = root.session?.message_count ?? 0;
        return [root.startedText,
            count === 1 ? Translation.tr("1 message") : count > 0 ? Translation.tr("%1 messages").arg(count) : "",
            root.showSource ? (root.session?.source ?? "") : ""].filter(part => part.length > 0).join(", ");
    }

    onClicked: {
        if (root.armed)
            root.armed = false;
        else
            root.openRequested();
    }

    Timer {
        id: disarm
        interval: 3000
        onTriggered: root.armed = false
    }

    AgentActionButton {
        id: bin
        // For the row under the pointer or the keyboard; its place is kept meanwhile, so
        // the title never re-elides under it.
        readonly property bool wanted: root.hovered || bin.hovered || root.activeFocus || bin.activeFocus || root.armed
        opacity: bin.wanted ? 1 : 0
        size: 36
        glyph: root.armed ? "delete_forever" : "delete"
        tip: root.armed ? Translation.tr("Press again to delete it") : Translation.tr("Delete this chat")
        colIcon: root.armed ? ClockStyle.colOnErrorContainer : root.colContent
        colBackground: root.armed ? ClockStyle.colErrorContainer : "transparent"
        colBackgroundHover: root.armed ? ClockStyle.colErrorContainerHover : ClockStyle.colSurfaceHover
        onClicked: {
            if (!root.armed) {
                root.armed = true;
                disarm.restart();
                return;
            }
            disarm.stop();
            root.armed = false;
            AgentService.deleteSession(root.session?.id ?? "");
        }
    }
}
