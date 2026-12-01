import QtQuick
import ".."
import "../settings"

// One Wi-Fi network. The connected one is tall, with a Disconnect button; click another to
// connect, or to stop connecting. A new one unfolds a place for its password.
Column {
    id: row

    required property NetworkPopover page
    required property var modelData
    readonly property bool linked: modelData?.connected ?? false
    readonly property bool known: modelData?.known ?? false
    readonly property bool joining: modelData !== null && NetworkState.joining === modelData
    readonly property bool asking: modelData !== null && NetworkState.asking === modelData
    property bool forgetting: false
    property bool revealed: false
    readonly property bool shown: NetworkState.open
    onShownChanged: forgetting = false
    onAskingChanged: {
        input.text = "";
        revealed = false;
        if (asking) input.forceActiveFocus();
        else if (NetworkState.open && NetworkState.asking === null) page.takeFocus();
    }

    width: parent?.width ?? 0

    Rectangle {
        id: face
        readonly property bool hovered: hover.hovered
        width: parent.width
        height: row.linked || row.forgetting ? 64 : 34
        radius: row.page.cornerRadius === 0 ? 0 : Math.min(8, Math.round(row.page.cornerRadius * 0.5))
        color: Qt.alpha(row.page.fgColor, row.linked || row.asking || hovered ? 0.05 : 0)
        clip: true
        Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Behavior on color { ColorAnimation { duration: Motion.durFast } }

        HoverHandler { id: hover; onHoveredChanged: if (!hovered) row.forgetting = false }

        MouseArea {
            anchors.fill: parent
            enabled: !row.linked && !row.forgetting
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: {
                if (row.joining) NetworkState.leave(row.modelData);
                else if (row.asking) NetworkState.stopAsking();
                else NetworkState.join(row.modelData);
            }
        }

        Text {
            id: mark
            x: 10
            width: 26
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            text: NetworkState.bars(row.modelData?.signalStrength ?? 0)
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
                color: row.linked || row.asking || face.hovered ? row.page.fgColor : row.page.mutedColor
                elide: Text.ElideRight
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: row.linked && !NetworkState.plugged ? NetworkState.trouble : ""
                font.family: Type.sans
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
                visible: row.joining && !row.forgetting
                text: "Connecting…"
                font.family: Type.sans
                font.pixelSize: Type.caption
                color: row.page.mutedColor
            }

            // Forget, while the pointer is over the row
            Item {
                width: face.hovered ? 24 : 0   // the name has the room otherwise
                height: 24
                anchors.verticalCenter: parent.verticalCenter
                visible: row.known && !row.joining && !row.asking && !row.forgetting
                opacity: face.hovered ? 1 : 0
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

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: !row.linked && !row.known && !row.joining && row.modelData !== null && !NetworkState.isOpen(row.modelData)
                text: "󰌾"
                font.family: Type.glyphs
                font.pixelSize: Type.caption
                color: row.page.mutedColor
            }

            SettingsButton {
                visible: row.linked && !row.forgetting
                theme: row.page.theme
                text: "Disconnect"
                onClicked: NetworkState.leave(row.modelData)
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
                onClicked: NetworkState.forget(row.modelData)
            }
        }
    }

    Unfold {
        open: row.asking
        Column {
            width: parent?.width ?? 0
            spacing: 8

            Rectangle {
                width: parent.width
                height: 34
                radius: row.page.cornerRadius === 0 ? 0 : 8
                color: row.page.bgColor
                border.width: 1
                border.color: input.activeFocus ? row.page.accentColor : row.page.borderColor
                Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

                TextInput {
                    id: input
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 36
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: row.revealed ? TextInput.Normal : TextInput.Password
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    color: row.page.fgColor
                    selectByMouse: true
                    clip: true
                    Keys.onReturnPressed: NetworkState.submit(text)
                    Keys.onEnterPressed: NetworkState.submit(text)
                    Keys.onEscapePressed: NetworkState.stopAsking()

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: input.text === ""
                        text: "Password"
                        font.family: Type.sans
                        font.pixelSize: Type.body
                        color: row.page.mutedColor
                    }
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.revealed ? "󰈉" : "󰈈"
                    font.family: Type.glyphs
                    font.pixelSize: Type.icon
                    color: eye.containsMouse ? row.page.fgColor : row.page.mutedColor
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                    MouseArea {
                        id: eye
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: row.revealed = !row.revealed
                    }
                }
            }

            Row {
                anchors.right: parent.right
                spacing: 6
                SettingsButton {
                    theme: row.page.theme
                    text: "Cancel"
                    onClicked: NetworkState.stopAsking()
                }
                SettingsButton {
                    theme: row.page.theme
                    kind: "primary"
                    text: "Connect"
                    enabled: input.text.length >= 8
                    onClicked: NetworkState.submit(input.text)
                }
            }
        }
    }
}
