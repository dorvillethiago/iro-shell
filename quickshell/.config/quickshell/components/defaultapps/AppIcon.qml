import QtQuick
import Quickshell
import ".."
import "../settings"

// An app's icon, or its first letter when there is none.
Item {
    id: icon
    required property var theme
    property var app: null
    readonly property string name: app?.icon ?? ""
    width: 22
    height: 22

    Image {
        id: image
        anchors.fill: parent
        source: icon.name === "" ? "" : icon.name.startsWith("/") ? "file://" + icon.name : Quickshell.iconPath(icon.name, true)
        sourceSize.width: 44
        sourceSize.height: 44
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        visible: status === Image.Ready
    }
    Label {
        theme: icon.theme
        role: "heading"
        anchors.centerIn: parent
        visible: image.status !== Image.Ready && image.status !== Image.Loading
        text: (icon.app?.name ?? "").charAt(0).toUpperCase()
        textFormat: Text.PlainText
    }
}
