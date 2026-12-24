pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// The island's Bluetooth page: Bluetooth with its switch and the paired devices (the connected ones
// lit, with their battery; a click connects; under the pointer: Disconnect, or Forget), a pairing
// question as a card of its own, and Add a device: a card of the devices nearby while it looks.
// State and actions are BluetoothState's; it runs its pairing helper while open.
Item {
    id: page

    required property var host       // the control panel: its colours and sizes

    readonly property color urgent: host.theme.urgent ?? Defaults.urgent

    // Looks only while the island shows it: closed, the page stays (it fades out, and the panel
    // reopens where it was) but stops looking
    readonly property bool looking: host.active
    onLookingChanged: looking ? BluetoothState.begin() : end()
    function end(): void {
        if (BluetoothState.open)
            BluetoothState.end();
    }
    Component.onCompleted: if (looking) BluetoothState.begin()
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
            host: page.host
            title: "Devices"   // the page is called Bluetooth already
            switchable: BluetoothState.adapter !== null && !BluetoothState.blocked
            switchOn: BluetoothState.on
            onSwitched: BluetoothState.togglePower()

            Line {
                visible: text !== ""
                text: BluetoothState.message
            }
            Line {
                visible: BluetoothState.on && BluetoothState.paired.length === 0 && !BluetoothState.adding
                text: "No devices yet"
            }
            Devices {
                visible: BluetoothState.on && BluetoothState.paired.length > 0
                devices: BluetoothState.paired
            }
            Line {
                visible: BluetoothState.error !== ""
                text: BluetoothState.error
                color: page.urgent
            }
            Row {
                visible: BluetoothState.on && !BluetoothState.adding
                topPadding: 2
                PagePill { host: page.host; text: "Add a device"; onClicked: BluetoothState.startAdding() }
            }
        }

        // A device asks to be paired
        PageCard {
            id: ask
            readonly property var question: BluetoothState.question
            readonly property bool confirm: question?.kind === "confirm"
            readonly property string device: BluetoothState.nameOf(question?.device ?? "")
            shown: question !== null
            host: page.host
            title: "Pairing"
            Line {
                text: !ask.confirm ? "Type this on " + ask.device + ", then press Enter."
                    : ask.question?.code ? "Does " + ask.device + " show this code?" : ask.device + " wants to pair."
                color: page.host.fg
                font.pixelSize: Type.body
            }
            Text {
                textFormat: Text.PlainText
                visible: text !== ""
                text: ask.question?.code ?? ""
                color: page.host.fg
                font.family: Type.mono
                font.pixelSize: 22
                font.weight: Type.strong
                font.letterSpacing: 2
            }
            Row {
                spacing: 6
                PagePill {
                    host: page.host
                    text: "Cancel"
                    onClicked: {
                        const device = BluetoothState.devices.find(d => d.dbusPath === ask.question?.device);
                        if (device) BluetoothState.cancelPair(device);
                        else BluetoothState.reply(false);
                    }
                }
                PagePill {
                    visible: ask.confirm
                    host: page.host
                    lit: true
                    text: "Pair"
                    onClicked: BluetoothState.reply(true)
                }
            }
        }

        // Looking for devices to pair
        PageCard {
            shown: BluetoothState.on && BluetoothState.adding
            host: page.host
            title: "Nearby"
            chip: "Stop looking"
            onChipClicked: BluetoothState.stopAdding()
            Line {
                visible: BluetoothState.nearby.length === 0
                text: "Looking… Put the device in pairing mode."
            }
            Devices {
                visible: BluetoothState.nearby.length > 0
                devices: BluetoothState.nearby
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

    // Devices, scrolling past a few
    component Devices: Item {
        id: devs
        property var devices: []
        width: parent?.width ?? 0
        height: Math.min(devFlick.contentHeight, 260)
        Flickable {
            id: devFlick
            anchors.fill: parent
            contentHeight: devList.implicitHeight
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            layer.enabled: contentHeight > height
            layer.effect: ScrollFade { view: devFlick }
            Column {
                id: devList
                width: devFlick.width
                spacing: 2
                add: Transition { NumberAnimation { property: "fresh"; from: 0; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                move: Transition { NumberAnimation { property: "y"; duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                Repeater {
                    model: devs.devices
                    Device {}
                }
            }
        }
    }

    // A device: a click pairs, connects, or stops what it is doing
    component Device: PageRow {
        id: dev
        required property var modelData
        readonly property bool linked: modelData?.connected ?? false
        readonly property bool known: modelData?.paired ?? false
        readonly property string doing: BluetoothState.asked[modelData?.dbusPath] ?? ""
        readonly property string battery: linked && (modelData?.batteryAvailable ?? false) ? Math.round(modelData.battery * 100) + "%" : ""
        property bool forgetting: false
        // Asked to forget: says so until the device lets go (it leaves the list), 10 s at most
        property bool removing: false
        onKnownChanged: if (!known) removing = false
        Timer { running: dev.removing; interval: 10000; onTriggered: dev.removing = false }
        required property int index
        property real fresh: 1          // one found later fades in
        opacity: dim * fresh * page.host.arrive(60 + 30 * Math.min(6, index))
        property real dim: removing ? 0.55 : 1
        Behavior on dim { NumberAnimation { duration: Motion.durFast } }
        host: page.host
        glyph: BluetoothState.icon(modelData?.icon ?? "")
        lit: linked
        name: forgetting ? "Forget " + (modelData?.name ?? "") + "?" : modelData?.name ?? ""
        status: removing ? "Forgetting…" : doing === "pair" ? "Pairing…" : doing === "connect" ? "Connecting…" : battery !== "" ? battery : linked ? "Connected" : ""
        clickable: !linked && !forgetting && !removing
        keepActions: forgetting
        actionsWanted: !removing && doing === "" && (linked || known || forgetting)
        onClicked: {
            if (doing === "pair") BluetoothState.cancelPair(modelData);
            else if (doing === "connect") BluetoothState.disconnectFrom(modelData);
            else if (known) BluetoothState.connectTo(modelData);
            else BluetoothState.pair(modelData);
        }
        onHoveredChanged: if (!hovered) forgetting = false
        // a question about forgetting goes with the page
        Connections { target: page; function onLookingChanged() { if (!page.looking) dev.forgetting = false; } }

        PagePill {
            visible: dev.linked && !dev.forgetting
            host: page.host
            glyph: "󰌸"   // a broken link: disconnect
            onClicked: BluetoothState.disconnectFrom(dev.modelData)
        }
        PagePill {
            visible: dev.known && !dev.forgetting
            host: page.host
            glyph: "󰆴"
            warn: true
            onClicked: dev.forgetting = true
        }
        PagePill {
            visible: dev.forgetting
            host: page.host
            plain: true
            text: "Cancel"
            onClicked: dev.forgetting = false
        }
        PagePill {
            visible: dev.forgetting
            host: page.host
            warn: true
            text: "Forget"
            onClicked: {
                dev.forgetting = false;
                dev.removing = true;
                BluetoothState.forget(dev.modelData);
            }
        }
    }
}
