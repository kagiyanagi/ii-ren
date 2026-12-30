.pragma library

const LIMIT = 1000;
const BODY_LIMIT = 2000;

function entryOf(notif) {
    return {
        id: notif.notificationId,
        appName: String(notif.appName || ""),
        appIcon: String(notif.appIcon || ""),
        summary: String(notif.summary || ""),
        body: String(notif.body || "").slice(0, BODY_LIMIT),
        time: notif.time
    };
}

function parse(text) {
    try {
        const list = JSON.parse(text || "[]");
        return Array.isArray(list) ? list.filter(e => e && e.time) : [];
    } catch (e) {
        return [];
    }
}

// An update (a download's progress) rewrites its own entry. Ids start over with each
// session, so only entries of this one count as the same notification.
function record(entries, entry, sessionStart) {
    const next = entries.slice(-LIMIT);
    for (let i = next.length - 1; i >= 0 && next[i].time >= sessionStart; i--) {
        if (next[i].id === entry.id) {
            next.splice(i, 1);
            break;
        }
    }
    next.push(entry);
    return next.slice(-LIMIT);
}

// By app, the app and the notification that came last first.
function groups(entries, query) {
    const q = String(query || "").trim().toLowerCase();
    const byApp = {};
    const order = [];
    for (let i = entries.length - 1; i >= 0; i--) {
        const e = entries[i];
        if (q && !(e.appName + "\n" + e.summary + "\n" + e.body).toLowerCase().includes(q))
            continue;
        if (!byApp[e.appName]) {
            byApp[e.appName] = { appName: e.appName, appIcon: e.appIcon, items: [] };
            order.push(byApp[e.appName]);
        }
        byApp[e.appName].items.push(e);
    }
    return order;
}
