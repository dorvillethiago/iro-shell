pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower

// The battery for the clock capsule: its charge, whether it is charging, and the time left.
Singleton {
    id: battery

    // Not readonly, so that tests can hand in their own. Bound from the start: UPower only
    // fills in the device once something uses it.
    property var device: UPower.displayDevice
    property bool settled: false    // from then on, changes are animated

    readonly property bool present: (device?.ready ?? false) && (device?.isLaptopBattery ?? false) && (device?.isPresent ?? false)
    readonly property int percent: Math.round(Math.max(0, Math.min(1, device?.percentage ?? 0)) * 100)
    readonly property int state: device?.state ?? UPowerDeviceState.Unknown
    readonly property bool charging: state === UPowerDeviceState.Charging
    readonly property bool low: !charging && percent <= 15
    // A step before: worth a look, not yet urgent (the warning color)
    readonly property bool runningLow: !charging && !low && percent <= 30
    // On the charger: charging, full, or held back from charging
    readonly property bool plugged: charging || state === UPowerDeviceState.FullyCharged || state === UPowerDeviceState.PendingCharge
    // Its glyph: a bolt on the charger, else filled as far as the charge
    readonly property string glyph: plugged ? "󰂄"
        : ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"][Math.round(percent / 10)]

    // What the tooltip says; the number itself is already on the bar.
    readonly property string detail: {
        if (!present) return "";
        if (charging) return (device.timeToFull > 0) ? "Full in about " + duration(device.timeToFull) : "Charging";
        if (state === UPowerDeviceState.FullyCharged) return "Fully charged";
        if (state === UPowerDeviceState.PendingCharge) return "Plugged in, not charging";
        if (state === UPowerDeviceState.Discharging && device.timeToEmpty > 0) return "About " + duration(device.timeToEmpty) + " left";
        return "";
    }

    function duration(seconds: real): string {
        const minutes = Math.max(1, Math.round(seconds / 60));
        const h = Math.floor(minutes / 60), m = minutes % 60;
        return h === 0 ? m + " min" : m === 0 ? h + " h" : h + " h " + m + " min";
    }

    Timer {
        interval: 1500
        running: true
        onTriggered: battery.settled = true
    }
}
