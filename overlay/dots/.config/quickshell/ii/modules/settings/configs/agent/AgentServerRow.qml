import QtQuick
import qs.services
import qs.services.agent
import qs.modules.common.widgets

/** Google's server as downloaded here: what it takes, a newer one, and away with it. One of your own is yours to update. */
AppSettingRow {
    id: root

    required property AgentSetupAgent agent
    readonly property var status: root.agent.status ?? ({})
    readonly property string size: {
        const bytes = root.status.size ?? 0;
        return bytes >= 1e9 ? Translation.tr("%1 GB").arg((bytes / 1e9).toFixed(1)) : Translation.tr("%1 MB").arg(Math.round(bytes / 1e6));
    }
    readonly property bool update: root.agent.latest.length > 0 && root.newer(root.agent.latest, root.status.version ?? "")
    property bool armed: false

    function newer(latest: string, current: string): bool {
        const a = latest.split(".").map(part => parseInt(part) || 0);
        const b = current.split(".").map(part => parseInt(part) || 0);
        for (let i = 0; i < Math.max(a.length, b.length); i++) {
            if ((a[i] ?? 0) !== (b[i] ?? 0))
                return (a[i] ?? 0) > (b[i] ?? 0);
        }
        return false;
    }

    Timer {
        running: root.armed
        interval: 5000
        onTriggered: root.armed = false
    }

    visible: (root.status.managed ?? false) && root.agent.job.length === 0
    symbol: "dns"
    title: Translation.tr("Google's agent server")
    description: root.armed ? Translation.tr("Frees %1. Your sign-in and your chats are kept").arg(root.size)
        : root.update ? Translation.tr("Version %1, %2. Version %3 is out").arg(root.status.version ?? "").arg(root.size).arg(root.agent.latest)
        : Translation.tr("Version %1, %2").arg(root.status.version ?? "").arg(root.size)

    AppRowButton {
        visible: root.update
        symbol: "upgrade"
        label: Translation.tr("Update")
        tooltip: Translation.tr("The sidebar keeps the version it is running until it next starts")
        onClicked: root.agent.install()
    }
    AppRowButton {
        danger: true
        filled: root.armed
        symbol: "delete"
        label: root.armed ? Translation.tr("Remove it now") : Translation.tr("Remove")
        onClicked: {
            if (root.armed)
                root.agent.remove();
            root.armed = !root.armed;
        }
    }
}
