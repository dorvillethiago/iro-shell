import QtQuick
import ".."
import "../settings"

// The code to compare, or to type on the device being paired.
Column {
    id: prompt
    required property BluetoothPopover page
    property var question: null
    readonly property bool confirm: question?.kind === "confirm"
    readonly property string device: BluetoothState.nameOf(question?.device ?? "")
    width: parent?.width ?? 0
    spacing: 10

    Text {
        width: parent.width
        text: !prompt.confirm ? "Type this on " + prompt.device + ", then press Enter."
            : prompt.question?.code ? "Does " + prompt.device + " show this code?" : prompt.device + " wants to pair."
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.family: Type.sans
        font.pixelSize: Type.body
        color: prompt.page.fgColor
    }
    Text {
        width: parent.width
        visible: text !== ""
        text: prompt.question?.code ?? ""
        horizontalAlignment: Text.AlignHCenter
        font.family: Type.mono
        font.pixelSize: 24
        font.letterSpacing: 4
        color: prompt.page.accentColor
    }
    Row {
        anchors.right: parent.right
        spacing: 6
        SettingsButton {
            theme: prompt.page.theme
            text: "Cancel"
            onClicked: {
                const device = BluetoothState.devices.find(d => d.dbusPath === prompt.question?.device);
                if (device) BluetoothState.cancelPair(device);
                else BluetoothState.reply(false);
            }
        }
        SettingsButton {
            visible: prompt.confirm
            theme: prompt.page.theme
            kind: "primary"
            text: "Pair"
            onClicked: BluetoothState.reply(true)
        }
    }
}
