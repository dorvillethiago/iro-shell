pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import "../../components"
import "../../components/settings" as S
import "../../components/hub" as H

// The island opened: the time, the apps' tray, Settings and Power; Wi-Fi, Do Not Disturb,
// Bluetooth and Night Light; the screen's brightness and the sound; the notifications. An arrow
// or a click on a tile's name opens its details (`page`): the side bar's popover for it, shown
// here, with a way back.
Item {
    id: panel

    property bool active: false
    property string page: ""
    property var theme: ({})
    property var screen: null
    signal pageRequested(string page)
    signal done()                   // something ran that ends it (a tray menu's entry)
    signal settingsRequested()
    // The app whose tray menu is open (page "tray")
    property var trayItem: null
    signal powerRequested()

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color accentInk: theme.background ?? Defaults.background
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color border: theme.border ?? Defaults.border
    readonly property color idle: Qt.rgba(surface.r + (muted.r - surface.r) * 0.21, surface.g + (muted.g - surface.g) * 0.21,
                                          surface.b + (muted.b - surface.b) * 0.21, 1)
    readonly property int tileRadius: Math.max(8, Math.min(18, (theme.container_radius ?? 16)))
    readonly property string output: screen?.name ?? ""

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

    readonly property real contentWidth: 320
    implicitWidth: page === "" ? contentWidth : Math.max(contentWidth, details.pageWidth)
    implicitHeight: page === "" ? main.implicitHeight : details.pageHeight + back.height + 12

    // ---- The main page
    Column {
        id: main
        width: panel.contentWidth
        spacing: 12
        opacity: panel.page === "" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

        // The time; the tray, Settings and Power
        Item {
            width: parent.width
            height: 24
            SystemClock {
                id: clock
                precision: SystemClock.Minutes
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatTime(clock.date, "hh:mm")
                color: panel.fg
                font.family: Type.sans
                font.pixelSize: Type.heading
                font.weight: Type.strong
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                Repeater {
                    model: SystemTray.items.values
                    Item {
                        id: trayIcon
                        required property var modelData
                        width: 16
                        height: 16
                        anchors.verticalCenter: parent.verticalCenter
                        Image {
                            anchors.fill: parent
                            source: trayIcon.modelData.icon
                            sourceSize.width: 32
                            opacity: trayArea.containsMouse ? 1 : 0.7
                            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                        }
                        MouseArea {
                            id: trayArea
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                const item = trayIcon.modelData;
                                if (mouse.button === Qt.MiddleButton) {
                                    item.secondaryActivate();
                                } else if (mouse.button === Qt.RightButton || item.onlyMenu) {
                                    if (item.hasMenu) {
                                        panel.trayItem = item;
                                        panel.pageRequested("tray");
                                    }
                                } else {
                                    item.activate();
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    visible: SystemTray.items.values.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 12
                    color: panel.border
                }
                Repeater {
                    model: [["󰒓", "settings"], ["󰐥", "power"]]
                    Text {
                        id: action
                        required property var modelData
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData[0]
                        color: actionArea.containsMouse ? panel.fg : panel.muted
                        font.family: Type.glyphs
                        font.pixelSize: 15
                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        MouseArea {
                            id: actionArea
                            anchors.fill: parent
                            anchors.margins: -5
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: action.modelData[1] === "settings" ? panel.settingsRequested() : panel.powerRequested()
                        }
                    }
                }
            }
        }

        // Tiles: the round button switches it, the rest opens its details
        Grid {
            columns: 2
            spacing: 12
            Repeater {
                // The same four tiles always, each reading its own state: a list rebuilt on every
                // change would replace the tiles, and nothing would animate
                model: ["network", "dnd", "bluetooth", "night"]
                Rectangle {
                    id: tile
                    required property string modelData
                    readonly property var info: panel.tileInfo(modelData)
                    readonly property bool on: info.on
                    width: (panel.contentWidth - 12) / 2
                    height: 60
                    radius: panel.tileRadius
                    color: tileArea.containsMouse ? Qt.lighter(panel.surface, 1.12) : panel.surface
                    border.color: panel.border
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                    // Switched: the button pops, and settles with a bounce
                    onOnChanged: pop.restart()
                    MouseArea {
                        id: tileArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.openTile(tile.modelData)
                    }
                    Rectangle {
                        id: knob
                        x: 11
                        anchors.verticalCenter: parent.verticalCenter
                        width: 36
                        height: 36
                        radius: 18
                        color: tile.on ? panel.accent : panel.idle
                        Behavior on color { ColorAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                        scale: knobArea.pressed ? Motion.scalePress : 1
                        Behavior on scale { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeSpring; easing.overshoot: 2.5 } }
                        SequentialAnimation {
                            id: pop
                            NumberAnimation { target: knob; property: "scale"; to: 1.14; duration: Motion.durInstant; easing.type: Motion.easeStandard }
                            NumberAnimation { target: knob; property: "scale"; to: 1; duration: Motion.durSlow; easing.type: Motion.easeSpring; easing.overshoot: 3 }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: tile.info.icon
                            color: tile.on ? panel.accentInk : panel.fg
                            Behavior on color { ColorAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                            font.family: Type.glyphs
                            font.pixelSize: 15
                        }
                        MouseArea {
                            id: knobArea
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.switchTile(tile.modelData)
                        }
                    }
                    Column {
                        x: 58
                        width: parent.width - x - 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: tile.info.name
                            color: panel.fg
                            font.family: Type.sans
                            font.pixelSize: Type.body
                            font.weight: Type.strong
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: tile.info.state
                            color: panel.muted
                            font.family: Type.sans
                            font.pixelSize: Type.caption
                        }
                    }
                }
            }
        }

        // The screen's brightness and the sound, each with its details
        Repeater {
            model: [
                { id: "brightness", name: "Display", icon: BrightnessState.glyph(panel.output),
                  value: (BrightnessState.screenOf(panel.output)?.value ?? 100) / 100, to: 1 },
                { id: "audio", name: "Sound", icon: AudioState.muted ? "󰝟" : "󰕾", value: AudioState.volume, to: UserSettings.volumeLimit }
            ]
            Rectangle {
                id: level
                required property var modelData
                width: panel.contentWidth
                height: 70
                radius: panel.tileRadius
                color: panel.surface
                border.color: panel.border
                Text {
                    x: 14
                    y: 12
                    text: level.modelData.name
                    color: panel.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    font.weight: Type.strong
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    y: 10
                    text: "󰅂"
                    color: arrowArea.containsMouse ? panel.fg : panel.muted
                    font.family: Type.glyphs
                    font.pixelSize: 13
                    MouseArea {
                        id: arrowArea
                        anchors.fill: parent
                        anchors.margins: -8
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.pageRequested(level.modelData.id)
                    }
                }
                Row {
                    x: 14
                    y: 38
                    spacing: 10
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: level.modelData.icon
                        color: panel.muted
                        font.family: Type.glyphs
                        font.pixelSize: 14
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            enabled: level.modelData.id === "audio"
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AudioState.toggleMute()
                        }
                    }
                    S.Slider {
                        anchors.verticalCenter: parent.verticalCenter
                        width: panel.contentWidth - 28 - 24
                        theme: panel.theme
                        from: 0
                        to: level.modelData.to
                        mark: level.modelData.id === "audio" && level.modelData.to > 1 ? 1 : NaN
                        muted: level.modelData.id === "audio" && AudioState.muted
                        value: level.modelData.value
                        onMoved: v => panel.setLevel(level.modelData.id, v)
                        onChosen: v => panel.setLevel(level.modelData.id, v)
                    }
                }
            }
        }

        // The notifications: the newest few, or that there are none
        Rectangle {
            width: panel.contentWidth
            height: Notifications.count === 0 ? 132 : notes.implicitHeight + 28
            radius: panel.tileRadius
            color: panel.surface
            border.color: panel.border
            Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

            Column {
                anchors.centerIn: parent
                spacing: 8
                visible: Notifications.count === 0
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 32
                    height: 32
                    radius: 16
                    color: panel.idle
                    Text {
                        anchors.centerIn: parent
                        text: "󰂚"
                        color: panel.muted
                        font.family: Type.glyphs
                        font.pixelSize: 14
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No notifications"
                    color: panel.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    font.weight: Type.strong
                }
            }

            Column {
                id: notes
                visible: Notifications.count > 0
                x: 14
                y: 14
                width: parent.width - 28
                spacing: 10
                Item {
                    width: parent.width
                    height: 18
                    Text {
                        text: Notifications.count === 1 ? "1 notification" : Notifications.count + " notifications"
                        color: panel.fg
                        font.family: Type.sans
                        font.pixelSize: Type.body
                        font.weight: Type.strong
                    }
                    Text {
                        anchors.right: parent.right
                        text: "󰅂"
                        color: allArea.containsMouse ? panel.fg : panel.muted
                        font.family: Type.glyphs
                        font.pixelSize: 13
                        MouseArea {
                            id: allArea
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.pageRequested("notifications")
                        }
                    }
                }
                Repeater {
                    model: Notifications.notificationList.slice(0, 3)
                    Column {
                        id: row
                        required property var modelData
                        width: notes.width
                        spacing: 1
                        Row {
                            spacing: 6
                            Text {
                                text: row.modelData.summary ?? ""
                                color: panel.fg
                                font.family: Type.sans
                                font.pixelSize: Type.body
                                elide: Text.ElideRight
                                width: Math.min(implicitWidth, notes.width - 90)
                            }
                            Text {
                                text: row.modelData.appName ?? ""
                                color: panel.muted
                                font.family: Type.sans
                                font.pixelSize: Type.caption
                                anchors.baseline: parent.children[0].baseline
                            }
                        }
                        Text {
                            width: notes.width
                            visible: text !== ""
                            text: (row.modelData.body ?? "").replace(/<[^>]*>/g, "").split("\n")[0]
                            color: panel.muted
                            font.family: Type.sans
                            font.pixelSize: Type.caption
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    // ---- A detail: the side bar's popover for it, here
    Item {
        id: back
        width: panel.contentWidth
        height: 22
        opacity: panel.page !== "" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        Row {
            spacing: 8
            anchors.verticalCenter: parent.verticalCenter
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰅁"
                color: backArea.containsMouse ? panel.fg : panel.muted
                font.family: Type.glyphs
                font.pixelSize: 13
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: panel.page === "tray" ? (panel.trayItem?.tooltipTitle || panel.trayItem?.title || panel.trayItem?.id || "")
                    : ({ audio: "Sound", brightness: "Display", network: "Wi-Fi", bluetooth: "Bluetooth", notifications: "Notifications" })[panel.page] ?? ""
                color: panel.fg
                font.family: Type.sans
                font.pixelSize: Type.body
                font.weight: Type.strong
            }
        }
        MouseArea {
            id: backArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: panel.pageRequested("")
        }
    }
    Loader {
        id: details
        y: back.height + 12
        active: panel.page !== ""
        opacity: panel.page !== "" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        // Not sized here: a Loader given a size forces it on the page, which then can't grow
        // (Bluetooth's list, once switched on)
        readonly property real pageWidth: (item as Item)?.width ?? 0
        readonly property real pageHeight: (item as Item)?.height ?? 0
        sourceComponent: ({ audio: audioPage, brightness: brightnessPage, network: networkPage,
                            bluetooth: bluetoothPage, notifications: notificationsPage, tray: trayPage })[panel.page] ?? null
    }
    // An app's tray menu: the hub's, drawn here (a platform menu can't be shown by this shell)
    Component {
        id: trayPage
        H.TrayMenu {
            width: panel.contentWidth
            item: panel.trayItem
            maxHeight: 420
            fgColor: panel.fg
            mutedColor: panel.muted
            accentColor: panel.accent
            hoverColor: panel.surface
            borderColor: panel.border
            onDone: panel.done()
        }
    }
    // The popovers keep their own content; here they lose their card (the island is it)
    Component {
        id: audioPage
        AudioPopover {
            // Does what it does on opening (looks for devices, starts the pairing helper), and
            // stops it as it goes, here as in the side bar
            Component.onCompleted: open()
            Component.onDestruction: closeInstant()
            bgOpacity: 0
            borderColor: "transparent"
            internalPadding: 0   // the island's padding is its
            fgColor: panel.fg
            mutedColor: panel.muted
            accentColor: panel.accent
            cornerRadius: panel.tileRadius
            onRequestClose: panel.pageRequested("")
        }
    }
    Component {
        id: brightnessPage
        BrightnessPopover {
            // Does what it does on opening (looks for devices, starts the pairing helper), and
            // stops it as it goes, here as in the side bar
            Component.onCompleted: open()
            Component.onDestruction: closeInstant()
            bgOpacity: 0
            borderColor: "transparent"
            internalPadding: 0   // the island's padding is its
            fgColor: panel.fg
            mutedColor: panel.muted
            accentColor: panel.accent
            cornerRadius: panel.tileRadius
            onRequestClose: panel.pageRequested("")
        }
    }
    Component {
        id: networkPage
        NetworkPopover {
            // Does what it does on opening (looks for devices, starts the pairing helper), and
            // stops it as it goes, here as in the side bar
            Component.onCompleted: open()
            Component.onDestruction: closeInstant()
            bgOpacity: 0
            borderColor: "transparent"
            internalPadding: 0   // the island's padding is its
            fgColor: panel.fg
            mutedColor: panel.muted
            accentColor: panel.accent
            cornerRadius: panel.tileRadius
            maxHeight: 700
            onRequestClose: panel.pageRequested("")
        }
    }
    Component {
        id: bluetoothPage
        BluetoothPopover {
            // Does what it does on opening (looks for devices, starts the pairing helper), and
            // stops it as it goes, here as in the side bar
            Component.onCompleted: open()
            Component.onDestruction: closeInstant()
            bgOpacity: 0
            borderColor: "transparent"
            internalPadding: 0   // the island's padding is its
            fgColor: panel.fg
            mutedColor: panel.muted
            accentColor: panel.accent
            cornerRadius: panel.tileRadius
            maxHeight: 700
            onRequestClose: panel.pageRequested("")
        }
    }
    Component {
        id: notificationsPage
        NotificationPopover {
            // Does what it does on opening (looks for devices, starts the pairing helper), and
            // stops it as it goes, here as in the side bar
            Component.onCompleted: open()
            Component.onDestruction: closeInstant()
            bgOpacity: 0
            borderColor: "transparent"
            internalPadding: 0   // the island's padding is its
            fgColor: panel.fg
            mutedColor: panel.muted
            accentColor: panel.accent
            cornerRadius: panel.tileRadius
            onRequestClose: panel.pageRequested("")
        }
    }

    readonly property string nightStart: {
        const m = UserSettings.values.night_start ?? 1200;
        return String(Math.floor(m / 60)).padStart(2, "0") + ":" + String(m % 60).padStart(2, "0");
    }

    // The round button switches; the rest of the tile opens the details
    // What a tile shows: its name, icon, whether it is on, and its state in words
    function tileInfo(id: string): var {
        const all = [
            { id: "network", name: "Wi-Fi", icon: NetworkState.wifiOn ? "󰖩" : "󰖪", on: NetworkState.wifiOn,
              state: NetworkState.plugged ? "Wired" : NetworkState.current?.name ?? (NetworkState.wifiOn ? "Not connected" : "Off") },
            { id: "dnd", name: "Do Not Disturb", icon: Notifications.dnd ? "󰂛" : "󰂚", on: Notifications.dnd,
              state: Notifications.dnd ? "On" : "Off" },
            { id: "bluetooth", name: "Bluetooth", icon: BluetoothState.on ? "󰂯" : "󰂲", on: BluetoothState.on,
              state: !BluetoothState.present ? "Not here" : !BluetoothState.on ? "Off"
                  : (BluetoothState.paired.find(d => d.connected)?.name ?? "On") },
            { id: "night", name: "Night Light", icon: "󰖔", on: (UserSettings.values.night_mode ?? "off") !== "off",
              state: ({ off: "Off", always: "On", scheduled: "From " + nightStart })[UserSettings.values.night_mode ?? "off"] ?? "Off" }
        ];
        return all.find(t => t.id === id) ?? { name: "", icon: "", on: false, state: "" };
    }
    function switchTile(id: string): void {
        if (id === "network") NetworkState.toggleWifi();
        else if (id === "dnd") Notifications.toggleDnd();
        else if (id === "bluetooth") BluetoothState.togglePower();
        else if (id === "night") UserSettings.set("night_mode", (UserSettings.values.night_mode ?? "off") === "off" ? "scheduled" : "off");
    }
    function openTile(id: string): void {
        if (id === "network" || id === "bluetooth") pageRequested(id);
        else switchTile(id);
    }
    function setLevel(id: string, value: real): void {
        if (id === "audio") AudioState.setVolume(value);
        else BrightnessState.set(output, value * 100);
    }
}
