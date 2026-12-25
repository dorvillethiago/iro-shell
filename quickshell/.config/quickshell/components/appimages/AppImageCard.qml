import QtQuick
import Quickshell
import ".."
import "../settings"

// One AppImage: installed (a click opens it), or still in Downloads with a button that adds it.
// State and actions stay in AppImagesPage; this is its layout.
Rectangle {
    id: card

    required property AppImagesPage page
    required property var modelData
    property bool installed: true
    readonly property var theme: page.themeData
    readonly property bool asking: page.confirming === modelData.path
    readonly property bool working: page.working === modelData.path

    height: 62
    radius: page.cardRadius
    color: installed && mouse.containsMouse && !asking ? page.surfaceColor : "transparent"
    border.width: 1
    border.color: asking ? page.urgentColor : page.borderColor

    // Deleted, or moved from Downloads: it fades, then the others close the gap
    opacity: page.leaving === modelData.path ? 0 : 1
    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

    Behavior on color { ColorAnimation { duration: Motion.durFast } }
    Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: card.installed
        hoverEnabled: true
        cursorShape: card.asking || !card.installed ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: {
            if (card.page.confirming !== "") card.page.confirming = "";
            else card.page.openApp(card.modelData.path);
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
            source: card.modelData.icon.startsWith("/") ? "file://" + card.modelData.icon
                : card.modelData.icon !== "" ? Quickshell.iconPath(card.modelData.icon, true) : ""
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
            text: card.modelData.title.charAt(0).toUpperCase()
        }
    }

    Column {
        anchors.left: icon.right
        anchors.leftMargin: 12
        anchors.right: side.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5

        Label { theme: card.theme; width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: card.modelData.title; font.weight: Type.strong }
        Item {
            width: parent.width
            height: file.implicitHeight
            SwapRow {
                shown: !card.asking
                width: parent.width
                Label {
                    id: file
                    theme: card.theme
                    role: "caption"
                    width: parent.width
                    elide: Text.ElideMiddle
                    textFormat: Text.PlainText
                    face: "mono"
                    text: card.modelData.file + " · " + card.page.sizeText(card.modelData.size)
                }
            }
            SwapRow {
                shown: card.asking
                width: parent.width
                Label { theme: card.theme; role: "caption"; width: parent.width; elide: Text.ElideRight; text: "Delete this app? Its own settings are kept." }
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
            SettingsButton {
                readonly property bool wanted: !card.installed || !card.modelData.launcher
                theme: card.theme
                kind: card.installed ? "normal" : "primary"
                icon: card.installed ? "" : "󰐕"
                text: card.working ? "Adding…" : card.installed ? "Add to launcher" : "Add"
                enabled: wanted && !card.page.busy
                opacity: !wanted ? 0 : enabled ? 1 : 0.45
                visible: opacity > 0.01
                onClicked: card.page.addApp(card.modelData.path)
            }
            SettingsButton { theme: card.theme; icon: "󰆴"; visible: card.installed; enabled: !card.page.busy; onClicked: card.page.confirming = card.modelData.path }
        }
        // Cancel takes the trash icon's place, so a double-click can't confirm.
        SwapRow {
            id: ask
            objectName: "cardQuestion"
            anchors.right: parent.right
            shown: card.asking
            SettingsButton { theme: card.theme; kind: "danger"; text: "Delete"; onClicked: card.page.removeApp(card.modelData.path) }
            SettingsButton { theme: card.theme; text: "Cancel"; onClicked: card.page.confirming = "" }
        }
    }
}
