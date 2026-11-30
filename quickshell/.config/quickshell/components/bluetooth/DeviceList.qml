pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."

// Device rows that fade in and slide to their place.
Column {
    id: list
    required property BluetoothPopover page
    property var devices: []
    width: parent?.width ?? 0
    spacing: 4
    visible: devices.length > 0

    add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard } }
    move: Transition { NumberAnimation { property: "y"; duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }

    Repeater {
        model: ScriptModel { values: list.devices }
        DeviceRow { page: list.page }
    }
}
