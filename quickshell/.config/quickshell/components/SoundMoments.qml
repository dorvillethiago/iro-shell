import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Services.UPower

// What Iro makes a sound for: what you might miss, or can't see well. Everything else is silent.
Scope {
    id: moments

    Connections {
        target: Moments
        function onHappened(kind: string, data: var): void {
            if (kind === "volume") moments.volumeChanged(data.muted);
            else if (kind === "notification") moments.notified(data.notification);
        }
    }

    // Notifications: none with Do Not Disturb (Moments leaves them out), for the unimportant, for
    // an app that makes its own sound, or for those a reload brings back. Several at once sound once.
    readonly property int notificationGap: 1500   // ms
    property double notifiedAt: 0
    function notified(n: var): void {
        if (!n || n.lastGeneration || n.urgency === NotificationUrgency.Low || n.hints?.["suppress-sound"]) return;
        const now = Date.now();
        if (now - notifiedAt < notificationGap) return;
        notifiedAt = now;
        Sounds.play("notification");
    }

    // The volume: a tick at the new level, unless something plays, which says it better. While a
    // key is held or a slider dragged, one at the start and one where it ends.
    property bool more: false
    function volumeChanged(muted: bool): void {
        if (settled.running) more = true;
        else tick(muted);
        settled.restart();
    }
    function tick(muted: bool): void {
        if (!muted && !AudioSpectrum.playing) Sounds.play("volume");
    }
    Timer {
        id: settled
        interval: 150
        onTriggered: {
            if (moments.more) moments.tick(AudioState.muted);
            moments.more = false;
        }
    }

    // The battery: once when it gets low, again only after the charger was in; and the charger
    // going in. Its values arrive one by one, and are unknown for a moment after sleep, so they
    // are read once they have settled. What is read first, after the start, isn't news.
    property bool known: false
    property bool warned: false
    property bool wasCharging: false
    readonly property bool charger: BatteryState.plugged
    readonly property bool low: BatteryState.onBattery && BatteryState.low
    onChargerChanged: power.restart()
    onLowChanged: power.restart()
    Timer {
        id: power
        running: true
        interval: moments.known ? 200 : 3000
        onTriggered: moments.readPower()
    }
    function readPower(): void {
        if (!BatteryState.present || BatteryState.state === UPowerDeviceState.Unknown) return;
        const plugged = known && charger && !wasCharging, gotLow = known && low && !warned;
        known = true;
        wasCharging = charger;
        warned = low || (warned && !charger);
        if (plugged) Sounds.play("charge");
        else if (gotLow) Sounds.play("battery");
    }
}
