import QtQuick
import Quickshell

// On a laptop's battery the terminal's cursor stays solid: its fade redraws the window all the
// time it runs. Computers without a battery are left alone.
Scope {
    id: cursor
    readonly property string wanted: !BatteryState.present ? "" : BatteryState.onBattery ? "solid" : "fade"
    onWantedChanged: settle.restart()
    Component.onCompleted: settle.restart()

    // The battery's first values come in one by one, and a plug can wobble
    Timer {
        id: settle
        interval: 1000
        onTriggered: if (cursor.wanted !== "") Quickshell.execDetached([Quickshell.shellPath("scripts/kitty-cursor.sh"), cursor.wanted])
    }
}
