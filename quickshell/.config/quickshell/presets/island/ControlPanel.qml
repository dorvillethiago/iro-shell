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
    // The apps in the tray, as the hub shows them (not the passive ones)
    readonly property var trayApps: SystemTray.items.values.filter(i => i && i.status !== Status.Passive)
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
    // Escape: back from a detail, then closed
    onActiveChanged: if (active) Qt.callLater(() => panel.forceActiveFocus())
    Keys.onEscapePressed: page !== "" ? pageRequested("") : done()
    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

    readonly property real contentWidth: 340
    readonly property real gap: 12
    readonly property real levelWidth: 52
    readonly property real levelHeight: 196
    readonly property real tileSize: (contentWidth - 2 * levelWidth - 3 * gap) / 2
    implicitWidth: page === "" ? contentWidth : Math.max(contentWidth, details.pageWidth)
    implicitHeight: page === "" ? main.implicitHeight : details.pageHeight + back.height + 12

    // ---- The main page
    Column {
        id: main
        width: panel.contentWidth
        spacing: 16
        opacity: panel.page === "" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

        // The time; the tray, Settings and Power
        Item {
            width: parent.width
            height: 46
            SystemClock {
                id: clock
                precision: SystemClock.Minutes
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    text: Qt.formatTime(clock.date, "hh:mm")
                    color: panel.fg
                    font.family: Type.mono
                    font.pixelSize: 26
                    font.weight: Font.Medium
                }
                Text {
                    text: Qt.formatDate(clock.date, "dddd, d MMMM")
                    color: panel.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                }
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Repeater {
                    model: panel.trayApps
                    // The hub's own button: the app's picture, grey until hovered
                    H.HubButton {
                        id: trayIcon
                        required property var modelData
                        width: 28
                        height: 28
                        iconSize: 16
                        anchors.verticalCenter: parent.verticalCenter
                        image: modelData.icon ?? ""
                        attention: modelData.status === Status.NeedsAttention
                        lit: panel.page === "tray" && panel.trayItem === modelData
                        fgColor: panel.fg
                        mutedColor: panel.muted
                        accentColor: panel.accent
                        hoverColor: panel.surface
                        onScrolled: (delta, horizontal) => modelData.scroll(delta, horizontal)
                        onClicked: button => {
                            const item = trayIcon.modelData;
                            if (button === Qt.MiddleButton) {
                                item.secondaryActivate();
                            } else if (button === Qt.RightButton || item.onlyMenu) {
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
                Rectangle {
                    visible: panel.trayApps.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 12
                    color: panel.border
                }
                Repeater {
                    model: [["󰒓", "settings"], ["󰐥", "power"]]
                    H.HubButton {
                        id: action
                        required property var modelData
                        width: 28
                        height: 28
                        iconSize: 16
                        anchors.verticalCenter: parent.verticalCenter
                        glyph: modelData[0]
                        fgColor: panel.fg
                        mutedColor: panel.muted
                        accentColor: panel.accent
                        hoverColor: panel.surface
                        onClicked: action.modelData[1] === "settings" ? panel.settingsRequested() : panel.powerRequested()
                    }
                }
            }
        }

        // Square tiles beside two tall levels, the tiles' two rows as tall as the levels
        Row {
            spacing: panel.gap
            Grid {
                columns: 2
                spacing: panel.gap
                Repeater {
                    // The same four tiles always, each reading its own state: a list rebuilt on every
                    // change would replace the tiles, and nothing would animate
                    model: ["network", "dnd", "bluetooth", "night"]
                    // The round button switches it, the rest opens its details
                    Rectangle {
                        id: tile
                        required property string modelData
                        readonly property var info: panel.tileInfo(modelData)
                        readonly property bool on: info.on
                        width: panel.tileSize
                        height: (panel.levelHeight - panel.gap) / 2
                        radius: panel.tileRadius
                        color: tileArea.containsMouse ? Qt.lighter(panel.surface, 1.12) : panel.surface
                        border.color: panel.border
                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        MouseArea {
                            id: tileArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.openTile(tile.modelData)
                        }
                        Rectangle {
                            id: knob
                            x: 12
                            y: 12
                            width: 34
                            height: 34
                            radius: 17
                            color: tile.on ? panel.accent : panel.idle
                            Behavior on color { ColorAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                            scale: knobArea.pressed ? Motion.scalePress : 1
                            Behavior on scale { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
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
                            x: 12
                            width: parent.width - 20
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 11
                            spacing: 1
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: tile.info.short ?? tile.info.name
                                color: panel.fg
                                font.family: Type.sans
                                font.pixelSize: Type.caption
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

            // The screen's brightness and the sound: drag or scroll; the icon opens the details
            Repeater {
                model: ["brightness", "audio"]
                Rectangle {
                    id: level
                    required property string modelData
                    readonly property bool sound: modelData === "audio"
                    readonly property real to: sound ? UserSettings.volumeLimit : 1
                    readonly property real value: sound ? AudioState.volume : (BrightnessState.screenOf(panel.output)?.value ?? 100) / 100
                    readonly property bool muted: sound && AudioState.muted
                    readonly property real shown: Math.max(0, Math.min(1, value / to))
                    width: panel.levelWidth
                    height: panel.levelHeight
                    radius: panel.levelWidth / 2
                    color: panel.surface
                    border.color: panel.border
                    clip: true

                    Rectangle {
                        id: fill
                        anchors.bottom: parent.bottom
                        width: parent.width
                        // Never shorter than round: the icon sits in it
                        height: Math.max(parent.width, parent.height * level.shown)
                        radius: parent.radius
                        color: level.muted ? panel.idle : panel.accent
                        Behavior on height { enabled: !levelArea.pressed; NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                        Behavior on color { ColorAnimation { duration: Motion.durNormal } }
                    }
                    // Full volume, where the sound can go past it
                    Rectangle {
                        visible: level.to > 1
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height * (1 - 1 / level.to)
                        width: 12
                        height: 2
                        radius: 1
                        color: fill.height > parent.height - y ? panel.accentInk : panel.muted
                        opacity: 0.6
                    }
                    Text {
                        id: levelIcon
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 15
                        text: level.sound ? (level.muted ? "󰝟" : "󰕾") : BrightnessState.glyph(panel.output)
                        color: level.muted ? panel.fg : panel.accentInk
                        font.family: Type.glyphs
                        font.pixelSize: 17
                    }
                    MouseArea {
                        id: levelArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        property real pressY: 0
                        property bool dragging: false
                        readonly property real iconTop: parent.height - parent.width
                        function valueAt(y: real): real {
                            return Math.max(0, Math.min(1, 1 - y / height)) * level.to;
                        }
                        onPressed: mouse => { pressY = mouse.y; dragging = false; }
                        onPositionChanged: mouse => {
                            if (!dragging && Math.abs(mouse.y - pressY) > 4) dragging = true;
                            if (dragging) panel.setLevel(level.modelData, valueAt(mouse.y));
                        }
                        onReleased: mouse => {
                            if (dragging) return;
                            if (mouse.y >= iconTop) panel.pageRequested(level.modelData);   // the icon: its details
                            else panel.setLevel(level.modelData, valueAt(mouse.y));
                        }
                        onWheel: wheel => {
                            const step = (wheel.angleDelta.y > 0 ? 0.05 : -0.05) * level.to;
                            panel.setLevel(level.modelData, Math.max(0, Math.min(level.to, level.value + step)));
                        }
                    }
                }
            }
        }

        // The notifications: the newest few; none, nothing
        Column {
            id: notes
            visible: Notifications.count > 0
            width: panel.contentWidth
            topPadding: 4
            spacing: 12
            Item {
                width: parent.width
                height: 18
                Text {
                    text: Notifications.count === 1 ? "1 notification" : Notifications.count + " notifications"
                    color: panel.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    font.weight: Type.strong
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.pageRequested("notifications")
                    }
                }
                Text {
                    anchors.right: parent.right
                    text: "Clear all"
                    color: clearArea.containsMouse ? panel.fg : panel.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                    MouseArea {
                        id: clearArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Notifications.dismissAll()
                    }
                }
            }
            Repeater {
                model: Notifications.notificationList.slice(0, 3)
                Item {
                    id: row
                    required property var modelData
                    width: notes.width
                    height: 38
                    RoundedPicture {
                        id: rowIcon
                        anchors.verticalCenter: parent.verticalCenter
                        width: 32
                        height: 32
                        radius: 9
                        color: panel.idle
                        inset: (row.modelData.image ?? "") !== "" ? 0 : 5
                        source: Notifications.resolveIcon(row.modelData.appIcon ?? "", row.modelData.image ?? "")
                        Text {
                            visible: rowIcon.status !== Image.Ready
                            anchors.centerIn: parent
                            text: "󰂚"
                            color: panel.muted
                            font.family: Type.glyphs
                            font.pixelSize: 13
                        }
                    }
                    Column {
                        x: 44
                        width: parent.width - x - 44
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Row {
                            spacing: 6
                            width: parent.width
                            Text {
                                id: rowSummary
                                text: row.modelData.summary ?? ""
                                color: panel.fg
                                font.family: Type.sans
                                font.pixelSize: Type.body
                                elide: Text.ElideRight
                                width: Math.min(implicitWidth, parent.width - 70)
                            }
                            Text {
                                text: row.modelData.appName ?? ""
                                color: panel.muted
                                font.family: Type.sans
                                font.pixelSize: Type.caption
                                anchors.baseline: rowSummary.baseline
                                elide: Text.ElideRight
                                width: Math.min(implicitWidth, 70)
                            }
                        }
                        Text {
                            width: parent.width
                            visible: text !== ""
                            text: (row.modelData.body ?? "").replace(/<[^>]*>/g, "").split("\n")[0]
                            color: panel.muted
                            font.family: Type.sans
                            font.pixelSize: Type.caption
                            elide: Text.ElideRight
                        }
                    }
                    Text {
                        anchors.right: parent.right
                        y: 3
                        text: Notifications.formatRelativeTime(Notifications.timestamps[row.modelData.id]).replace(" ago", "")
                        color: panel.muted
                        font.family: Type.sans
                        font.pixelSize: Type.caption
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
            lookAfter: Motion.durSlow + 150   // once the island has grown into it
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
            maxHeight: 640
            scrollPill: false   // no padding of its own to sit in; the fade shows there is more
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
            { id: "dnd", name: "Do Not Disturb", short: "Quiet", icon: Notifications.dnd ? "󰂛" : "󰂚", on: Notifications.dnd,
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
