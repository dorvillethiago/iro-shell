import QtQuick
import ".."
import "../settings"

// One installed web app. Clicking the card opens it.
// State and actions stay in WebAppsPage; this is its layout.
Rectangle {
    id: card

    required property WebAppsPage page
    required property var modelData
    readonly property var theme: page.themeData
    readonly property string title: modelData.title || modelData.name
    readonly property bool asking: page.confirming === modelData.name
    // The identifier is only worth showing when the title doesn't already say it.
    readonly property bool showName: title.toLowerCase().replace(/[^a-z0-9]+/g, "-") !== modelData.name

    height: 62
    radius: page.cardRadius
    color: mouse.containsMouse && !asking ? Lit.tile(page.themeData) : "transparent"
    border.width: 1
    border.color: asking ? page.urgentColor : page.borderColor

    // Removed: it fades, then the others close the gap
    opacity: page.leaving === modelData.name ? 0 : 1
    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: card.asking ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: {
            if (card.page.confirming !== "") card.page.confirming = "";
            else card.page.openApp(card.modelData.name);
        }
    }

    Rectangle {
        id: icon
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 36
        height: 36
        radius: card.page.iconRadius
        color: card.theme.background ?? Defaults.background

        Image {
            id: image
            anchors.centerIn: parent
            width: 24
            height: 24
            source: card.modelData.icon?.startsWith("/") ? "file://" + card.modelData.icon : ""
            sourceSize.width: 48
            sourceSize.height: 48
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            visible: status === Image.Ready
        }
        Label {
            theme: card.theme
            role: "heading"
            anchors.centerIn: parent
            visible: image.status !== Image.Ready
            text: card.title.charAt(0).toUpperCase()
        }
    }

    Column {
        anchors.left: icon.right
        anchors.leftMargin: 12
        anchors.right: side.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5

        Row {
            spacing: 8
            Label { theme: card.theme; text: card.title; textFormat: Text.PlainText; font.weight: Type.strong; anchors.verticalCenter: parent.verticalCenter }
            SwapRow {
                shown: !card.asking
                anchors.verticalCenter: parent.verticalCenter
                Label { theme: card.theme; role: "caption"; face: "mono"; text: card.modelData.name; visible: card.showName; anchors.verticalCenter: parent.verticalCenter }
                Badge { theme: card.theme; text: "Running"; highlighted: true; visible: card.modelData.running === true }
                Badge { theme: card.theme; text: "Isolated"; visible: card.modelData.isolated === true }
            }
        }
        Item {
            width: parent.width
            height: address.implicitHeight
            SwapRow {
                shown: !card.asking
                width: parent.width
                Label {
                    id: address
                    theme: card.theme
                    role: "caption"
                    width: parent.width
                    textFormat: Text.PlainText
                    face: "mono"
                    text: card.modelData.url.replace(/^https?:\/\//, "")
                }
            }
            SwapRow {
                shown: card.asking
                width: parent.width
                Label { theme: card.theme; role: "caption"; width: parent.width; text: "Remove this app? Its login data is kept." }
            }
        }
    }

    Item {
        id: side
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        width: (card.asking ? ask : act).implicitWidth
        height: 28

        SwapRow {
            id: act
            objectName: "cardActions"
            anchors.right: parent.right
            shown: !card.asking
            SettingsButton { theme: card.theme; icon: "󰑐"; onClicked: card.page.refreshIcon(card.modelData.name) }
            SettingsButton { theme: card.theme; icon: "󰆴"; onClicked: card.page.confirming = card.modelData.name }
        }
        // Cancel takes the trash icon's place, so a double-click can't confirm.
        SwapRow {
            id: ask
            objectName: "cardQuestion"
            anchors.right: parent.right
            shown: card.asking
            SettingsButton { theme: card.theme; kind: "danger"; text: "Remove"; onClicked: card.page.removeApp(card.modelData.name) }
            SettingsButton { theme: card.theme; text: "Cancel"; onClicked: card.page.confirming = "" }
        }
    }
}
