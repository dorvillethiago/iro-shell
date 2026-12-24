pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Networking
import ".."
import "../settings"

// The island's Wi-Fi page: Wi-Fi with its switch and its networks (the connected one lit; a click
// connects, a new one asks its password here; under the pointer: Disconnect, or Forget for a known
// one), then each cable with its switch and how it is, or Internet when there is neither. State and
// actions are NetworkState's; it looks for networks while open.
Item {
    id: page

    required property var host       // the control panel: its colours and sizes

    readonly property color urgent: host.theme.urgent ?? Defaults.urgent

    // Looks only while the island shows it: closed, the page stays (it fades out, and the panel
    // reopens where it was) but stops looking
    readonly property bool looking: host.active
    onLookingChanged: looking ? NetworkState.begin() : end()
    function end(): void {
        if (NetworkState.open)
            NetworkState.end();
    }
    Component.onCompleted: if (looking) NetworkState.begin()
    Component.onDestruction: end()

    implicitWidth: host.contentWidth
    implicitHeight: cards.implicitHeight
    width: implicitWidth
    height: implicitHeight

    Column {
        id: cards
        width: parent.width
        spacing: page.host.gap

        PageCard {
            shown: NetworkState.wifi !== null
            host: page.host
            title: "Networks"   // the page is called Wi-Fi already
            switchable: !NetworkState.blocked
            switchOn: NetworkState.wifiOn
            onSwitched: NetworkState.toggleWifi()

            Line {
                visible: NetworkState.blocked
                text: "Wi-Fi is blocked by a switch or airplane mode."
            }
            Line {
                visible: NetworkState.wifiOn && NetworkState.networks.length === 0
                text: "Looking for networks…"
            }
            Item {
                visible: NetworkState.networks.length > 0
                width: parent.width
                height: Math.min(flick.contentHeight, 300)
                Flickable {
                    id: flick
                    anchors.fill: parent
                    contentHeight: list.implicitHeight
                    interactive: contentHeight > height
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    layer.enabled: contentHeight > height
                    layer.effect: ScrollFade { view: flick }
                    Column {
                        id: list
                        width: flick.width
                        spacing: 2
                        add: Transition { NumberAnimation { property: "fresh"; from: 0; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                        move: Transition { NumberAnimation { property: "y"; duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                        Repeater {
                            model: ScriptModel { values: NetworkState.networks }
                            Network {}
                        }
                    }
                }
            }
            Row {
                visible: NetworkState.trouble === "Sign-in needed" && !NetworkState.plugged
                PagePill { host: page.host; lit: true; text: "Sign in"; onClicked: NetworkState.signIn() }
            }
            Line {
                visible: NetworkState.error !== ""
                text: NetworkState.error
                color: page.urgent
            }
        }

        Repeater {
            model: ScriptModel { values: NetworkState.wired }
            PageCard {
                id: cable
                required property var modelData
                readonly property bool busy: modelData?.state === ConnectionState.Connecting
                host: page.host
                title: NetworkState.wired.length > 1 ? "Ethernet " + (modelData?.name ?? "") : "Ethernet"
                switchable: modelData?.hasLink ?? false
                switchOn: switchable && ((modelData?.connected ?? false) || busy)
                onSwitched: NetworkState.toggleWired(modelData)
                // The cable: lit while it carries the connection
                PageRow {
                    host: page.host
                    glyph: "󰈀"
                    lit: cable.modelData?.connected ?? false
                    clickable: false
                    name: !(cable.modelData?.hasLink ?? false) ? "No cable plugged in"
                        : cable.busy ? "Connecting…"
                        : !cable.modelData.connected ? "Disconnected"
                        : cable.modelData === NetworkState.plugged && NetworkState.trouble !== "" ? NetworkState.trouble
                        : "Connected"
                    status: (cable.modelData?.connected ?? false) ? NetworkState.speed(cable.modelData.linkSpeed) : ""
                }
                Row {
                    visible: NetworkState.trouble === "Sign-in needed" && cable.modelData === NetworkState.plugged
                    PagePill { host: page.host; lit: true; text: "Sign in"; onClicked: NetworkState.signIn() }
                }
                Line {
                    visible: NetworkState.error !== "" && NetworkState.wifi === null
                    text: NetworkState.error
                    color: page.urgent
                }
            }
        }

        PageCard {
            shown: NetworkState.wifi === null && NetworkState.wired.length === 0
            host: page.host
            title: "Internet"
            Line {
                visible: text !== ""
                text: NetworkState.message
            }
        }
    }

    // A line of text in a card
    component Line: Text {
        textFormat: Text.PlainText
        width: parent?.width ?? 0
        color: page.host.muted
        font.family: Type.sans
        font.pixelSize: Type.caption
        wrapMode: Text.Wrap
    }

    // A network: a click connects (or stops connecting); a new secured one unfolds its password
    component Network: Column {
        id: net
        required property var modelData
        readonly property bool linked: modelData?.connected ?? false
        readonly property bool known: modelData?.known ?? false
        readonly property bool joining: modelData !== null && NetworkState.joining === modelData
        readonly property bool asking: modelData !== null && NetworkState.asking === modelData
        property bool forgetting: false
        // Asked to forget: says so until the network is no longer known, 10 s at most
        property bool removing: false
        onKnownChanged: if (!known) removing = false
        Timer { running: net.removing; interval: 10000; onTriggered: net.removing = false }
        required property int index
        property real fresh: 1          // one found later fades in
        opacity: dim * fresh * page.host.arrive(60 + 30 * Math.min(6, index))
        property real dim: removing ? 0.55 : 1
        Behavior on dim { NumberAnimation { duration: Motion.durFast } }
        property bool revealed: false
        onAskingChanged: {
            input.text = "";
            revealed = false;
            if (asking) input.forceActiveFocus();
            // the field folds away: the keys go back to the page, so the next Escape reaches
            // what shows it (the island goes back, a popover closes)
            else if (input.activeFocus) page.forceActiveFocus();
        }
        width: parent?.width ?? 0
        spacing: 6

        PageRow {
            id: netRow
            host: page.host
            glyph: NetworkState.bars(net.modelData?.signalStrength ?? 0)
            lit: net.linked
            name: net.forgetting ? "Forget " + (net.modelData?.name ?? "") + "?" : net.modelData?.name ?? ""
            status: net.removing ? "Forgetting…"
                  : net.joining ? "Connecting…"
                  : net.linked ? (!NetworkState.plugged && NetworkState.trouble !== "" ? NetworkState.trouble : "Connected")
                  : ""
            statusGlyph: !net.linked && !net.known && !net.joining && net.modelData !== null && !NetworkState.isOpen(net.modelData) ? "󰌾" : ""
            clickable: !net.linked && !net.forgetting && !net.removing
            keepActions: net.forgetting
            actionsWanted: !net.removing && (net.linked || net.known || net.forgetting)
            onClicked: {
                if (net.joining) NetworkState.leave(net.modelData);
                else if (net.asking) NetworkState.stopAsking();
                else NetworkState.join(net.modelData);
            }
            onHoveredChanged: if (!hovered) net.forgetting = false
            // a question about forgetting goes with the page
            Connections { target: page; function onLookingChanged() { if (!page.looking) net.forgetting = false; } }

            PagePill {
                visible: net.linked && !net.forgetting
                host: page.host
                glyph: "󰌸"   // a broken link: disconnect
                onClicked: NetworkState.leave(net.modelData)
            }
            PagePill {
                visible: net.known && !net.forgetting && !net.joining
                host: page.host
                glyph: "󰆴"
                warn: true
                onClicked: net.forgetting = true
            }
            PagePill {
                visible: net.forgetting
                host: page.host
                plain: true
                text: "Cancel"
                onClicked: net.forgetting = false
            }
            PagePill {
                visible: net.forgetting
                host: page.host
                warn: true
                text: "Forget"
                onClicked: {
                    net.forgetting = false;
                    net.removing = true;
                    NetworkState.forget(net.modelData);
                }
            }
        }

        // Its password: shown or hidden; Enter or Connect, Escape or Cancel
        Item {
            visible: opacity > 0.01
            opacity: net.asking ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            width: parent.width
            height: net.asking ? 34 : 0
            Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            clip: true
            Rectangle {
                id: field
                width: parent.width - buttons.width - 8
                height: 30
                anchors.verticalCenter: parent.verticalCenter
                radius: page.host.rr(Math.max(6, page.host.tileRadius - 6))
                color: Qt.darker(page.host.surface, 1.2)
                border.color: input.activeFocus ? page.host.accent : page.host.border
                TextInput {
                    id: input
                    x: 10
                    width: parent.width - 40
                    anchors.verticalCenter: parent.verticalCenter
                    echoMode: net.revealed ? TextInput.Normal : TextInput.Password
                    color: page.host.fg
                    selectionColor: page.host.accent
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    clip: true
                    Keys.onReturnPressed: NetworkState.submit(text)
                    Keys.onEnterPressed: NetworkState.submit(text)
                    Keys.onEscapePressed: NetworkState.stopAsking()
                    Text {
                        textFormat: Text.PlainText
                        visible: input.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Password"
                        color: page.host.muted
                        font: input.font
                    }
                }
                Text {
                    textFormat: Text.PlainText
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: net.revealed ? "󰈉" : "󰈈"
                    color: eye.containsMouse ? page.host.fg : page.host.muted
                    font.family: Type.glyphs
                    font.pixelSize: 14
                    MouseArea {
                        id: eye
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: net.revealed = !net.revealed
                    }
                }
            }
            Row {
                id: buttons
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                PagePill { host: page.host; plain: true; text: "Cancel"; onClicked: NetworkState.stopAsking() }
                PagePill { host: page.host; lit: true; text: "Connect"; onClicked: NetworkState.submit(input.text) }
            }
        }
    }
}
