pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import ".."

// The island's Sound page: where the sound goes and how loud, with Boost (past 100%); where it
// comes from and how loud, with Listen (hear the microphone) and, while it is on, how loud that
// is heard. A device is chosen by a click.
Item {
    id: page

    required property var host       // the control panel: its colours and sizes

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource
    readonly property var sinks: (Pipewire.nodes?.values ?? []).filter(n => n && n.audio && n.isSink && !n.isStream)
    readonly property var sources: (Pipewire.nodes?.values ?? []).filter(n => n && n.audio && !n.isSink && !n.isStream)
    PwObjectTracker {
        objects: page.sinks.concat(page.sources)
    }

    // Without a microphone there is nothing to listen to
    onSourceChanged: if (!source) MicMonitor.turnOff()

    implicitWidth: host.contentWidth
    implicitHeight: cards.implicitHeight
    width: implicitWidth
    height: implicitHeight

    // A device's name without what every one of them says
    function nameOf(n: var): string {
        const full = n?.nickname || n?.description || n?.name || "Device";
        return full.replace(/\s*\(.*\)\s*$/, "").replace(/\s+High Definition Audio Controller/i, "")
                   .replace(/\s+(Digital|Analog|Pro|Multichannel|Mono|Stereo)\b.*$/i, "").trim() || full;
    }
    // How it is plugged in
    function busOf(n: var): string {
        const p = n?.properties ?? {}, all = ((n?.name ?? "") + " " + (n?.description ?? "")).toLowerCase();
        const bus = String(p["device.bus"] ?? "").toLowerCase();
        if (bus === "bluetooth" || all.includes("bluez")) return "Bluetooth";
        if (all.includes("hdmi") || all.includes("displayport")) return "HDMI";
        if (bus === "usb" || all.includes("usb")) return "USB";
        return "Built-in";
    }
    function iconOf(n: var, output: bool): string {
        const all = ((n?.name ?? "") + " " + (n?.description ?? "")).toLowerCase();
        if (all.includes("piano") || all.includes("midi")) return "󰘚";
        if (all.includes("headphone") || all.includes("headset") || all.includes("bluez")) return "󰋋";
        if (!output || all.includes("mic")) return all.includes("cam") ? "󰄀" : "󰍬";
        if (all.includes("hdmi") || all.includes("displayport")) return "󰍹";
        return "󰓃";
    }

    function setVolume(node: var, value: real, limit: real): void {
        if (node?.audio) node.audio.volume = Math.max(0, Math.min(limit, value));
    }
    // Turning it off brings a louder volume back to 100%
    function toggleBoost(): void {
        UserSettings.set("volume_boost", !UserSettings.volumeBoost);
        if (UserSettings.ready && !UserSettings.volumeBoost && (sink?.audio?.volume ?? 0) > 1) setVolume(sink, 1, 1);
    }

    Column {
        id: cards
        width: parent.width
        spacing: page.host.gap

        Card {
            title: "Output"
            chip: "Boost"
            chipOn: UserSettings.volumeBoost
            onChipClicked: page.toggleBoost()
            Level {
                node: page.sink
                limit: UserSettings.volumeLimit
                glyph: (page.sink?.audio?.muted ?? false) ? "󰝟" : "󰕾"
            }
            Repeater {
                model: page.sinks
                DeviceRow {
                    output: true
                    current: page.sink
                    onChose: node => Pipewire.preferredDefaultAudioSink = node
                }
            }
        }

        Card {
            visible: page.sources.length > 0
            title: "Input"
            chip: "Listen"
            chipOn: MicMonitor.on
            onChipClicked: MicMonitor.toggle()
            Level {
                node: page.source
                limit: 1
                glyph: (page.source?.audio?.muted ?? false) ? "󰍭" : "󰍬"
            }
            // While listening, how loud the microphone is heard (it starts quiet, at 30%): it
            // folds open and fades in, and fades and folds away when Listen goes off
            Item {
                id: listenRow
                readonly property bool shown: MicMonitor.on && MicMonitor.node !== null
                width: parent.width
                height: shown ? 26 : 0
                opacity: shown ? 1 : 0
                visible: height > 0.5
                clip: true
                Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                Level {
                    node: MicMonitor.node
                    limit: 1
                    glyph: "󰋋"
                }
            }
            Repeater {
                model: page.sources
                DeviceRow {
                    output: false
                    current: page.source
                    onChose: node => Pipewire.preferredDefaultAudioSource = node
                }
            }
            Text {
                textFormat: Text.PlainText
                width: parent.width
                visible: text !== ""
                text: MicMonitor.error
                color: page.host.theme.urgent ?? Defaults.urgent
                font.family: Type.sans
                font.pixelSize: Type.caption
                wrapMode: Text.Wrap
            }
        }
    }

    // A card: its title, a chip that switches something, then what it holds
    component Card: Rectangle {
        id: card
        property string title
        property string chip
        property bool chipOn: false
        signal chipClicked()
        default property alias content: inner.data
        width: page.width
        height: inner.implicitHeight + 24
        // As the page opens, one card after another
        opacity: page.host.arrive(30 + 45 * Math.min(3, y / 90))
        transform: Translate { y: 6 * (1 - page.host.arrive(30 + 45 * Math.min(3, card.y / 90))) }
        radius: page.host.tileRadius
        color: page.host.surface
        border.color: page.host.border
        Column {
            id: inner
            x: 12
            y: 12
            width: parent.width - 24
            spacing: 8
            Item {
                width: parent.width
                height: 26
                Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.title
                    color: page.host.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    font.weight: Type.strong
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: chipText.implicitWidth + 20
                    height: 24
                    radius: page.host.rr(12)
                    color: card.chipOn ? page.host.accent
                         : Qt.rgba(page.host.fg.r, page.host.fg.g, page.host.fg.b, chipArea.containsMouse ? 0.14 : 0.08)
                    Behavior on color { ColorAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                    Text {
                        textFormat: Text.PlainText
                        id: chipText
                        anchors.centerIn: parent
                        text: card.chip
                        color: card.chipOn ? page.host.accentInk : page.host.fg
                        font.family: Type.sans
                        font.pixelSize: Type.caption
                        Behavior on color { ColorAnimation { duration: Motion.durNormal } }
                    }
                    MouseArea {
                        id: chipArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.chipClicked()
                    }
                }
            }
        }
    }

    // How loud: drag, click or scroll; the icon mutes; the number beside it
    // A device's level: the shared pill; a click on its icon mutes it
    component Level: LevelPill {
        id: level
        property var node
        property real limit: 1
        host: page.host
        value: node?.audio?.volume ?? 0
        to: limit
        muted: node?.audio?.muted ?? false
        // a step of 5%: up never pulls a louder volume down to the limit
        step: (v, direction) => direction > 0 && v >= level.limit ? v : Math.min(level.limit, UserSettings.stepVolume(v, direction * 0.05))
        onMoved: v => page.setVolume(level.node, v, Math.max(level.limit, level.value))
        onIconClicked: if (level.node?.audio) level.node.audio.muted = !level.node.audio.muted
    }

    // A device: its icon (lit when it is the one in use), name and how it is plugged in
    component DeviceRow: Item {
        id: row
        required property var modelData
        required property int index
        opacity: page.host.arrive((output ? 60 : 105) + 30 * Math.min(4, index))
        property bool output: true
        property var current: null
        readonly property bool chosen: current !== null && current?.id === modelData?.id
        signal chose(var node)
        width: parent.width
        height: 30
        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: -6
            anchors.rightMargin: -6
            radius: page.host.rr(Math.max(6, page.host.tileRadius - 6))
            color: Qt.rgba(page.host.fg.r, page.host.fg.g, page.host.fg.b, 0.06)
            opacity: rowArea.containsMouse && !row.chosen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        }
        Rectangle {
            id: knob
            anchors.verticalCenter: parent.verticalCenter
            width: 24
            height: 24
            radius: page.host.rr(12)
            color: row.chosen ? page.host.accent : page.host.idle
            Behavior on color { ColorAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: page.iconOf(row.modelData, row.output)
                color: row.chosen ? page.host.accentInk : page.host.fg
                font.family: Type.glyphs
                font.pixelSize: 12
                Behavior on color { ColorAnimation { duration: Motion.durNormal } }
            }
        }
        Text {
            textFormat: Text.PlainText
            anchors.left: knob.right
            anchors.leftMargin: 10
            anchors.right: bus.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: page.nameOf(row.modelData)
            color: page.host.fg
            font.family: Type.sans
            font.pixelSize: Type.body
            elide: Text.ElideRight
        }
        Text {
            textFormat: Text.PlainText
            id: bus
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: page.busOf(row.modelData)
            color: page.host.muted
            font.family: Type.sans
            font.pixelSize: Type.caption
        }
        MouseArea {
            id: rowArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: row.chosen ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: if (!row.chosen) row.chose(row.modelData)
        }
    }
}
