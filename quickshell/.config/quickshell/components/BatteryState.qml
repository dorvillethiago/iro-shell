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

    readonly property bool present: (device?.ready ?? false) && (device?.isLaptopBattery ?? false) && (device?.isPresent ?? false)
    readonly property int percent: Math.round(Math.max(0, Math.min(1, device?.percentage ?? 0)) * 100)
    readonly property int state: device?.state ?? UPowerDeviceState.Unknown
    readonly property bool charging: state === UPowerDeviceState.Charging
    readonly property bool low: !charging && percent <= 15
    // A step before: worth a look, not yet urgent (the warning color)
    readonly property bool runningLow: !charging && !low && percent <= 30
    // On the charger: charging, full, or held back from charging
    readonly property bool plugged: charging || state === UPowerDeviceState.FullyCharged || state === UPowerDeviceState.PendingCharge
    // A laptop running on its battery: what costs power for looks waits for the charger
    readonly property bool onBattery: present && !plugged
    // Its glyph: a bolt on the charger, else filled as far as the charge
    readonly property string glyph: plugged ? "󰂄"
        : ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"][Math.round(percent / 10)]
}
