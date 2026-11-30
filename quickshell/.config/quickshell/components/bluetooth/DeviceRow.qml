import QtQuick
import ".."
import "../settings"

// One device. Connected ones are tall, with their battery and a Disconnect button; click
// another to connect it, to pair it when it is new, or to stop either.
Rectangle {
    id: row

    required property BluetoothPopover page
    required property var modelData
    readonly property bool linked: modelData?.connected ?? false
    readonly property bool known: modelData?.paired ?? false
    readonly property string doing: BluetoothState.asked[modelData?.dbusPath] ?? ""
    readonly property bool hovered: hover.hovered
    property bool forgetting: false
    readonly property bool shown: BluetoothState.open
    onShownChanged: forgetting = false
    readonly property string battery: linked && (modelData?.batteryAvailable ?? false) ? Math.round(modelData.battery * 100) + "%" : ""

    width: parent?.width ?? 0
    height: linked || forgetting ? 64 : 34
    radius: page.cornerRadius === 0 ? 0 : Math.min(8, Math.round(page.cornerRadius * 0.5))
    color: Qt.alpha(page.fgColor, linked || hovered ? 0.05 : 0)
    clip: true
    Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
    Behavior on color { ColorAnimation { duration: Motion.durFast } }

    HoverHandler { id: hover; onHoveredChanged: if (!hovered) row.forgetting = false }

    MouseArea {
        anchors.fill: parent
        enabled: !row.linked && !row.forgetting
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (row.doing === "pair") BluetoothState.cancelPair(row.modelData);
            else if (row.doing === "connect") BluetoothState.disconnectFrom(row.modelData);
            else if (row.known) BluetoothState.connectTo(row.modelData);
            else BluetoothState.pair(row.modelData);
        }
    }

    Text {
        id: mark
        x: 10
        width: 26
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        text: BluetoothState.icon(row.modelData?.icon ?? "")
        font.family: Type.glyphs
        font.pixelSize: row.linked ? Type.pageIcon : 16
        color: row.linked ? row.page.accentColor : row.page.mutedColor
        Behavior on color { ColorAnimation { duration: Motion.durFast } }
        Behavior on font.pixelSize { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
    }

    Column {
        anchors.left: mark.right
        anchors.leftMargin: 10
        anchors.right: side.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        Text {
            width: parent.width
            text: row.modelData?.name ?? ""
            textFormat: Text.PlainText   // strangers choose these names
            font.family: Type.sans
            font.pixelSize: row.linked ? Type.heading : Type.caption
            font.weight: row.linked ? Type.strong : Font.Normal
            color: row.linked || row.hovered ? row.page.fgColor : row.page.mutedColor
            elide: Text.ElideRight
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
        }
        Text {
            width: parent.width
            visible: text !== ""
            text: row.battery
            font.family: Type.mono
            font.pixelSize: Type.caption
            color: row.page.mutedColor
        }
    }

    Row {
        id: side
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: row.doing !== "" && !row.forgetting
            text: row.doing === "pair" ? "Pairing…" : "Connecting…"
            font.family: Type.sans
            font.pixelSize: Type.caption
            color: row.page.mutedColor
        }

        // Forget, while the pointer is over the row
        Item {
            width: row.hovered ? 24 : 0   // the name has the room otherwise
            height: 24
            anchors.verticalCenter: parent.verticalCenter
            visible: row.known && row.doing === "" && !row.forgetting
            opacity: row.hovered ? 1 : 0
            Behavior on width { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

            Text {
                anchors.centerIn: parent
                text: "󰆴"
                font.family: Type.glyphs
                font.pixelSize: Type.icon
                color: bin.containsMouse ? row.page.urgentColor : row.page.mutedColor
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
            }
            MouseArea {
                id: bin
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: row.forgetting = true
            }
        }

        SettingsButton {
            visible: row.linked && !row.forgetting
            theme: row.page.theme
            text: "Disconnect"
            onClicked: BluetoothState.disconnectFrom(row.modelData)
        }
        SettingsButton {
            visible: row.forgetting
            theme: row.page.theme
            text: "Cancel"
            onClicked: row.forgetting = false
        }
        SettingsButton {
            visible: row.forgetting
            theme: row.page.theme
            kind: "danger"
            text: "Forget"
            onClicked: BluetoothState.forget(row.modelData)
        }
    }
}
