pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// Under the Share button: what sharing is and the folder to choose, or how it is going, with
// another folder or an end to it. It lies over all of its parent, so a click elsewhere closes it.
Item {
    id: over

    required property WallpaperPage page
    readonly property var theme: page.themeData
    property bool isOpen: false
    property rect from: Qt.rect(0, 0, 0, 0)   // the button, where it was
    readonly property alias panel: card       // what the keys move in
    property bool on: false                   // as it was while it showed: it doesn't change on its way out
    readonly property bool sharing: page.sharedFolder !== ""
    onSharingChanged: if (isOpen) on = sharing

    function openFor(button: Item): void {
        from = button.mapToItem(over, 0, 0, button.width, button.height);
        on = sharing;
        isOpen = true;
    }
    function close(): bool {
        if (!isOpen) return false;
        isOpen = false;
        return true;
    }

    anchors.fill: parent
    visible: card.opacity > 0.001

    MouseArea {
        anchors.fill: parent
        enabled: over.isOpen
        onClicked: over.close()
        onWheel: over.close()
    }

    Rectangle {
        id: card
        x: Math.max(0, Math.min(over.from.right - width, over.width - width))
        y: over.from.bottom + 6 - Math.round((1 - opacity) * 4)     // 4 px into place as it comes
        width: 270
        height: body.implicitHeight + 24
        radius: over.page.themeRadius === 0 ? 0 : 12
        color: over.theme.surface ?? Defaults.surface
        border.width: 1
        border.color: over.theme.border ?? Defaults.border
        opacity: over.isOpen ? 1 : 0
        enabled: over.isOpen
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }

        MouseArea {
            anchors.fill: parent
            onWheel: wheel => wheel.accepted = true
        }

        Column {
            id: body
            x: 12
            y: 12
            width: parent.width - 24
            spacing: 6

            Label { theme: over.theme; role: "heading"; text: "Share between computers" }
            Label {
                theme: over.theme
                role: "caption"
                width: parent.width
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                textFormat: Text.PlainText
                text: !over.on ? "Choose a folder in your drive. Iro keeps your wallpapers and collections there too, for your other computers."
                    : over.page.sharedState === "missing" ? "Your drive isn't there right now. Iro looks again when you open the wallpapers."
                    : over.page.sharedState === "partial" ? "Some of it couldn't be copied. Iro tries again when you open the wallpapers."
                    : over.page.sharedState === "ok" ? "Your wallpapers and collections are in your drive too. One you put in the trash here goes to the trash on your other computers as well."
                    : "Copying to and from your drive."
            }
            Label {
                theme: over.theme
                role: "caption"
                face: "mono"
                width: parent.width
                visible: over.on && text !== ""
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                text: over.page.sharedFolder === "" ? "" : over.page.sharedFolder.replace(/\/$/, "") + "/Iro"
            }
            Item { width: 1; height: 2 }
            Row {
                spacing: 8
                SettingsButton { theme: over.theme; kind: over.on ? "normal" : "primary"; text: over.on ? "Change folder" : "Choose a folder"; onClicked: over.page.chooseShared() }
                SettingsButton { theme: over.theme; visible: over.on; text: "Stop sharing"; onClicked: over.page.stopSharing() }
            }
        }
    }
}
