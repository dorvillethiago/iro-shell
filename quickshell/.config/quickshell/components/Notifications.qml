pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "."

// Unified Notification Daemon & State Controller
// Powered by Quickshell.Services.Notifications (D-Bus org.freedesktop.Notifications)
Singleton {
    id: notifs

    // Signal emitted when a new notification arrives and should pop up as a toast banner
    signal toastRequested(var notification)

    // The core D-Bus NotificationServer instance
    NotificationServer {
        id: notificationServer
        keepOnReload: true
        actionsSupported: true
        imageSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        persistenceSupported: true

        onNotification: (notif) => {
            notifs.handleIncoming(notif);
        }
    }

    readonly property alias server: notificationServer

    // Persistent Do Not Disturb (DND) state
    PersistentProperties {
        id: notifState
        property bool dnd: false
    }

    readonly property bool dnd: notifState.dnd

    function toggleDnd(): void {
        notifState.dnd = !notifState.dnd;
    }

    function setDnd(val): void {
        notifState.dnd = Boolean(val);
    }

    // Active unread / tracked notification count
    readonly property int count: notificationServer.trackedNotifications?.values?.length ?? 0

    // Notification list in reverse-chronological order (newest first)
    readonly property var notificationList: {
        if (!notificationServer || !notificationServer.trackedNotifications) return [];
        const vals = notificationServer.trackedNotifications.values;
        if (!vals) return [];
        return vals.slice().reverse();
    }

    // Internal timestamps map for relative time rendering (id -> Date.now())
    property var timestamps: ({})

    function handleIncoming(notif): void {
        // Track the notification so it stays in the Notification Center
        notif.tracked = true;

        // Save timestamp
        const t = Object.assign({}, timestamps);
        t[notif.id] = Date.now();
        timestamps = t;

        // Emit toast signal if Do Not Disturb is NOT active
        if (!notifState.dnd) {
            toastRequested(notif);
        }
    }

    // Apps with notifications and how many each has, newest first, as JSON.
    function summarize(list): string {
        const counts = new Map();
        for (const n of list) {
            const app = n.appName || "Unknown app";
            counts.set(app, (counts.get(app) ?? 0) + 1);
        }
        return JSON.stringify(Array.from(counts, ([app, count]) => ({ app, count })));
    }
    function summary(): string {
        return summarize(notificationList);
    }

    function dismiss(notif): void {
        if (!notif) return;
        try {
            notif.dismiss();
        } catch (e) {}
    }

    function dismissAll(): void {
        if (!notificationServer || !notificationServer.trackedNotifications) return;
        const items = notificationServer.trackedNotifications.values.slice();
        for (let i = 0; i < items.length; i++) {
            try {
                items[i].dismiss();
            } catch (e) {}
        }
    }

    function invokeAction(notif, action): void {
        if (!action) return;
        try {
            action.invoke();
            if (notif && !notif.resident) {
                notif.dismiss();
            }
        } catch (e) {}
    }

    // Helper to format relative human-readable timestamps
    function formatRelativeTime(ts): string {
        if (!ts) return "Just now";
        const diffMs = Date.now() - ts;
        if (diffMs < 45000) return "Just now";
        const diffMin = Math.floor(diffMs / 60000);
        if (diffMin < 60) return diffMin + "m ago";
        const diffHours = Math.floor(diffMin / 60);
        if (diffHours < 24) return diffHours + "h ago";
        const d = new Date(ts);
        return UserSettings.formatTime(d.getHours() * 60 + d.getMinutes());
    }

    // Notification text comes from any app (and, through browsers, any website), and rich
    // text can fetch remote images. Only <b>, <i>, <u> and <br> stay markup.
    function safeMarkup(text): string {
        const escaped = part => part
            .replace(/&(?!(?:amp|lt|gt|quot|apos|#[0-9]+|#x[0-9a-fA-F]+);)/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;");
        return String(text ?? "")
            .replace(/<\/?(?:a|img)(?=[\s\/>])[^>]*>/gi, "")
            .split(/(<\/?[biu]>|<br\s*\/?>|\r?\n)/i)   // odd entries are the allowed breaks
            .map((part, i) => i % 2 === 0 ? escaped(part) : (part.startsWith("<") ? part : "<br>"))
            .join("");
    }

    // Resolve application icon from icon name or path. Web addresses are never loaded.
    function resolveIcon(iconName, imagePath): string {
        if (imagePath && imagePath.length > 0) {
            if (imagePath.startsWith("/")) return "file://" + imagePath;
            if (/^(file|image):/i.test(imagePath)) return imagePath;
        }
        if (!iconName || iconName.length === 0) return "";
        if (iconName.startsWith("/")) return "file://" + iconName;
        const resolved = Quickshell.iconPath(iconName, true);
        return resolved ? ("file://" + resolved) : "";
    }
}
