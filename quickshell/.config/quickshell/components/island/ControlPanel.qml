pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import ".."
import "../pages"
import "../settings" as S

// The island opened: the time and date, the apps' tray, Settings and Power; Wi-Fi and Bluetooth
// in one card, Do Not Disturb and Night Light beside it; the screen's brightness and the sound;
// what plays; the notifications. A click on a row's name, or on a level's device, opens its
// details (`page`): the side bar's popover for it, shown here, with a way back.
Item {
    id: panel

    property bool active: false
    property string page: ""
    // The tabs, left to right; the wheel moves between them. It opens on the panel.
    readonly property var tabs: ["theme", "wallpaper", "media", "panel", "inbox"]
    property string tab: "panel"
    signal tabRequested(string tab)
    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    property var screen: null
    signal pageRequested(string page)
    signal done()                   // something ran that ends it (a tray menu's entry)
    signal settingsRequested()
    // The apps in the tray, as the tray shows them (not the passive ones)
    readonly property var trayApps: SystemTray.items.values.filter(i => i && i.status !== Status.Passive)
    // The app whose tray menu is open (page "tray")
    property var trayItem: null
    property bool trayMenu: false   // the inbox tab shows that app's menu
    signal powerRequested()


    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color accentInk: theme.background ?? Defaults.background
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color border: theme.border ?? Defaults.border
    readonly property color idle: Qt.rgba(surface.r + (muted.r - surface.r) * 0.21, surface.g + (muted.g - surface.g) * 0.21,
                                          surface.b + (muted.b - surface.b) * 0.21, 1)
    readonly property int tileRadius: square ? 0 : Math.max(8, Math.min(18, (theme.container_radius ?? 16)))
    readonly property string output: screen?.name ?? ""

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    // Escape: back from a detail, then closed
    onActiveChanged: {
        if (active) {
            Qt.callLater(() => panel.forceActiveFocus());
            clockArrive.restart();
        } else {
            keyStop = "";
            switcher.stop();
            scrubOut.stop();
            scrubBack.stop();
            scrubbing = false;
            shownTab = tab;
            tabBody.opacity = 1;
            tabDrop.y = 0;
        }
    }
    // ---- The keys. Ctrl+Tab and Ctrl+Shift+Tab go through the tabs, and Left and Right too
    // while no ring shows, on every tab (the themes and the wallpapers step through theirs with Up
    // and Down; the inbox and the music have rings of their own: InboxPage.key, MediaCenter.key). On the control center
    // Up and Down bring a ring to a tile and the arrows move it; Space switches (plays, mutes),
    // Enter opens (the details, the music); on a level Left and Right change it, on the music
    // they skip. Escape takes the ring away, then goes back from a detail, then closes.
    property string keyStop: ""
    readonly property var stopRows: [["settings", "power"], ["network", "dnd"], ["bluetooth", "night"], ["brightness"], ["audio"]]
        .concat(MediaState.hasMedia ? [["media"]] : [])
    onPageChanged: {
        keyStop = "";
        if (page === "" && active) forceActiveFocus();
    }
    onShownTabChanged: {
        keyStop = "";
        if (active && shownTab !== "wallpaper" && shownTab !== "theme") forceActiveFocus();
    }
    onStopRowsChanged: if (keyStop !== "" && !stopRows.some(r => r.includes(keyStop))) keyStop = "audio"
    function stepTab(dir: int): void {
        const i = tabs.indexOf(tab) + dir;
        if (i >= 0 && i < tabs.length) tabRequested(tabs[i]);
    }
    function levelValue(id: string): real {
        return id === "audio" ? AudioState.volume : (BrightnessState.screenOf(output)?.value ?? 100) / 100;
    }
    function moveStop(dx: int, dy: int): bool {
        const rows = stopRows;
        if (keyStop === "") {
            if (dy === 0) return false;
            keyStop = dy > 0 ? "network" : rows[rows.length - 1][0];
            return true;
        }
        const r = rows.findIndex(row => row.includes(keyStop));
        const c = rows[r].indexOf(keyStop);
        if (dy !== 0) {
            const next = rows[Math.max(0, Math.min(rows.length - 1, r + dy))];
            keyStop = next[Math.min(c, next.length - 1)];
        } else if (keyStop === "brightness" || keyStop === "audio") {
            const to = keyStop === "audio" ? UserSettings.volumeLimit : 1;
            setLevel(keyStop, Math.max(0, Math.min(to, levelValue(keyStop) + dx * 0.05 * to)));
        } else if (keyStop === "media") {
            if (dx < 0) MediaState.previous();
            else MediaState.next();
        } else {
            keyStop = rows[r][Math.max(0, Math.min(rows[r].length - 1, c + dx))];
        }
        return true;
    }
    function actStop(open: bool): void {
        const id = keyStop;
        if (id === "settings") settingsRequested();
        else if (id === "power") powerRequested();
        else if (id === "media") open ? tabRequested("media") : MediaState.togglePlaying();
        else if (id === "audio" || id === "brightness") {
            if (open) pageRequested(id);
            else if (id === "audio") AudioState.toggleMute();
        } else open ? openTile(id) : switchTile(id);
    }
    Keys.onPressed: event => {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        const tabKey = ctrl && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab);
        // The inbox and the music have their own (a ring of their own); what they leave comes here
        if (!tabKey && page === "" && ((shownTab === "inbox" && inbox.key(event)) || (shownTab === "media" && media.key(event)))) {
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Escape) {
            if (keyStop !== "") keyStop = "";
            else if (page !== "") pageRequested("");
            else done();
        } else if (tabKey) {
            stepTab(event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) ? -1 : 1);
        } else if (page !== "") {
            return;     // a detail's own keys
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
            const dx = event.key === Qt.Key_Left ? -1 : 1;
            if (shownTab !== "panel" || !moveStop(dx, 0)) stepTab(dx);
        } else if (shownTab === "panel" && (event.key === Qt.Key_Up || event.key === Qt.Key_Down)) {
            moveStop(0, event.key === Qt.Key_Up ? -1 : 1);
        } else if (shownTab === "panel" && keyStop !== "" && (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            actStop(event.key !== Qt.Key_Space);
        } else {
            return;
        }
        event.accepted = true;
    }
    // Arriving, it waits for what showed before (the hover card's clock) to be gone
    Behavior on opacity {
        SequentialAnimation {
            PauseAnimation { duration: panel.active ? Motion.durInstant : 0 }
            NumberAnimation { duration: Motion.durFast }
        }
    }

    readonly property real contentWidth: 340
    readonly property real gap: 10
    readonly property real halfWidth: (contentWidth - gap) / 2
    readonly property real rowHeight: 54
    readonly property color cardHover: Qt.lighter(surface, 1.12)
    // The tab that shows: it changes once the one before has gone (`switcher`), and the island
    // takes the new one's size between the two. Set, never bound: bound, it followed the tab at once,
    // with no fade, until the panel had closed once
    property string shownTab
    Component.onCompleted: shownTab = tab
    onTabChanged: {
        if (tab !== "inbox")
            trayMenu = false;
        // Back to the tab that still shows, after a change was cut short (a slide began while the
        // page was leaving): it shows again, not left faded out
        if (tab === shownTab) {
            if (active && !switcher.running && tabBody.opacity < 1)
                scrubBack.restart();
            return;
        }
        // Closed, it goes to the tab at once: it opens showing it
        if (!active) {
            switcher.stop();
            shownTab = tab;
            tabBody.opacity = 1;
            tabDrop.y = 0;
        } else {
            switcher.restart();
        }
    }
    SequentialAnimation {
        id: switcher
        NumberAnimation { target: tabBody; property: "opacity"; to: 0; duration: Motion.durInstant; easing.type: Motion.easeExit }
        ScriptAction { script: { panel.shownTab = panel.tab; tabDrop.y = -4; } }
        ParallelAnimation {
            NumberAnimation { target: tabBody; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
            NumberAnimation { target: tabDrop; property: "y"; to: 0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }
    readonly property real bodyWidth: shownTab === "inbox" ? contentWidth
        : shownTab === "wallpaper" ? strip.implicitWidth
        : shownTab === "theme" ? themes.implicitWidth
        : shownTab === "media" ? media.implicitWidth
        : page === "" ? contentWidth : Math.max(contentWidth, details.pageWidth)
    readonly property real bodyHeight: shownTab === "inbox" ? inbox.implicitHeight
        : shownTab === "wallpaper" ? strip.implicitHeight
        : shownTab === "theme" ? themes.implicitHeight
        : shownTab === "media" ? media.implicitHeight
        : page === "" ? main.implicitHeight : details.y + details.pageHeight
    implicitWidth: Math.max(contentWidth, bodyWidth)
    implicitHeight: tabDots.y + tabDots.height

    // The wheel, where nothing under the pointer takes it (a level, a list, the wallpapers):
    // sliding through the tabs, down to the right; a sideways slide too, left to the right, also
    // over the wallpapers and the inbox (they keep only the up and down); on the panel's own
    // page only, not in a detail
    property real wheelSum: 0
    // A WheelHandler takes one direction: one for up and down, one for sideways
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        enabled: panel.active && panel.page === ""
        onWheel: event => panel.slide(event, false)
    }
    WheelHandler {
        orientation: Qt.Horizontal
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        enabled: panel.active && panel.page === ""
        onWheel: event => panel.slide(event, true)
    }
    function slide(event, sideways: bool): void {
        // A list that scrolls keeps its up and down, also at its end
        if (!sideways && overScroller(event.x, event.y)) {
            wheelSum = 0;
            return;
        }
        // Sliding through the tabs: the first bit of a slide picks the next tab and the page
        // leaves; sliding on goes on choosing (the dots follow); once the slide rests, the
        // tab chosen shows
        wheelRest.restart();
        wheelSum += sideways ? event.angleDelta.x : event.angleDelta.y;
        const dir = wheelSum < 0 ? 1 : -1;
        if (!scrubbing) {
            if (Math.abs(wheelSum) < 30) return;
            const next = tabs.indexOf(tab) + dir;
            wheelSum = 0;
            if (next < 0 || next >= tabs.length) return;
            scrubIndex = next;
            scrubbing = true;
            switcher.stop();
            scrubBack.stop();
            scrubOut.restart();
            return;
        }
        if (Math.abs(wheelSum) < 120) return;
        wheelSum = 0;
        scrubIndex = Math.max(0, Math.min(tabs.length - 1, scrubIndex + dir));
    }
    property bool scrubbing: false
    property int scrubIndex: 0
    NumberAnimation { id: scrubOut; target: tabBody; property: "opacity"; to: 0; duration: Motion.durFast; easing.type: Motion.easeExit }
    // Back where it started: the page comes back as a new one would
    ParallelAnimation {
        id: scrubBack
        NumberAnimation { target: tabBody; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        NumberAnimation { target: tabDrop; property: "y"; from: -4; to: 0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }
    // The slide has rested: the tab chosen shows
    Timer {
        id: wheelRest
        interval: 180
        onTriggered: {
            panel.wheelSum = 0;
            if (!panel.scrubbing)
                return;
            panel.scrubbing = false;
            scrubOut.stop();
            const t = panel.tabs[panel.scrubIndex];
            if (t !== panel.tab)
                panel.tabRequested(t);
            else if (panel.shownTab !== panel.tab)
                switcher.restart();     // a change cut short: the tab chosen, not the one left over
            else
                scrubBack.restart();
        }
    }
    function overScroller(x: real, y: real): bool {
        const views = [];
        if (shownTab === "wallpaper") views.push(strip.wheelRow);
        if (shownTab === "theme") views.push(themes.wheelRow);
        if (shownTab === "inbox" && inbox.noteList.interactive) views.push(inbox.noteList);
        return views.some(v => {
            const p = v.mapFromItem(panel, x, y);
            return v.visible && p.x >= 0 && p.y >= 0 && p.x <= v.width && p.y <= v.height;
        });
    }

    // The time, Settings and Power: the same on every tab
    Item {
        id: topBar
        width: panel.implicitWidth
        height: 48
        SystemClock {
            id: clock
            precision: SystemClock.Minutes
        }
        // The time and the date arrive drifting right, as the hover card's leave
        SequentialAnimation {
            id: clockArrive
            PropertyAction { target: clockShift; property: "x"; value: -14 }
            PauseAnimation { duration: Motion.durInstant }
            NumberAnimation { target: clockShift; property: "x"; to: 0; duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
        }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            transform: Translate { id: clockShift }
            Text {
                textFormat: Text.PlainText
                id: bigClock
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatTime(clock.date, "hh:mm")
                color: panel.fg
                font.family: Type.sans
                font.pixelSize: 42
                font.weight: Type.strong
                font.features: { "tnum": 1 }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    textFormat: Text.PlainText
                    text: Qt.formatDate(clock.date, "dddd")
                    color: panel.muted
                    font.family: Type.sans
                    font.pixelSize: Type.body
                }
                Text {
                    textFormat: Text.PlainText
                    text: Qt.formatDate(clock.date, "d MMMM")
                    color: panel.muted
                    font.family: Type.sans
                    font.pixelSize: Type.body
                }
            }
        }
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Repeater {
                model: [["󰒓", "settings"], ["󰐥", "power"]]
                GlyphButton {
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
                    KeyRing { ringColor: panel.accent; shown: panel.keyStop === action.modelData[1]; radius: panel.rr(width / 2 + 3) }
                }
            }
        }
    }

    // ---- What the tab holds, under the header: it fades out, and in with a little drop, as
    // the tabs change
    Item {
        id: tabBody
        objectName: "tabBody"
        y: topBar.height + 16
        width: panel.implicitWidth
        height: panel.bodyHeight
        transform: Translate { id: tabDrop }

    ThemeStrip {
        id: themes
        visible: panel.shownTab === "theme"
        active: panel.active && panel.shownTab === "theme"
        theme: panel.theme
        onDone: panel.done()
    }
    WallpaperStrip {
        id: strip
        visible: panel.shownTab === "wallpaper"
        active: panel.active && panel.shownTab === "wallpaper"
        theme: panel.theme
        onDone: panel.done()
    }
    MediaCenter {
        id: media
        visible: panel.shownTab === "media"
        active: panel.active && panel.shownTab === "media"
        tabbed: true
        theme: panel.theme
    }

    // ---- The notifications and the tray's apps (InboxPage)
    InboxPage {
        id: inbox
        host: panel
        visible: panel.shownTab === "inbox"
    }

    // ---- The panel: its own page
    Column {
        id: main
        width: panel.contentWidth
        spacing: 16
        visible: panel.shownTab === "panel" && opacity > 0.01
        opacity: panel.page === "" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

        // Wi-Fi and Bluetooth in one card; Do Not Disturb and Night Light beside it. The round
        // button switches; the rest of a Wi-Fi or Bluetooth row opens its details
        Row {
            spacing: panel.gap
            Rectangle {
                width: panel.halfWidth
                height: 2 * panel.rowHeight + panel.gap
                radius: panel.tileRadius
                color: panel.surface
                border.color: panel.border
                Column {
                    anchors.fill: parent
                    anchors.topMargin: 5
                    anchors.bottomMargin: 5
                    Repeater {
                        model: ["network", "bluetooth"]
                        ToggleRow {
                            width: parent.width
                            height: (parent.height) / 2
                            hoverable: true
                            onOpened: panel.openTile(modelData)
                        }
                    }
                }
            }
            Column {
                spacing: panel.gap
                Repeater {
                    model: ["dnd", "night"]
                    Rectangle {
                        id: card
                        required property string modelData
                        width: panel.halfWidth
                        height: panel.rowHeight
                        radius: panel.tileRadius
                        color: cardRow.hovered || cardRow.keyed ? panel.cardHover : panel.surface
                        border.color: panel.border
                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        KeyRing { ringColor: panel.accent; shown: cardRow.keyed; radius: panel.rr(parent.radius + 3) }
                        ToggleRow {
                            id: cardRow
                            modelData: card.modelData
                            anchors.fill: parent
                            onOpened: panel.openTile(modelData)
                        }
                    }
                }
            }
        }

        // The screen's brightness and the sound: drag, click or scroll; the device opens details
        Rectangle {
            width: panel.contentWidth
            height: levels.implicitHeight + 32
            radius: panel.tileRadius
            color: panel.surface
            border.color: panel.border
            Column {
                id: levels
                x: 12
                y: 16
                width: parent.width - 24
                spacing: 12
                Repeater {
                    model: ["brightness", "audio"]
                    Item {
                        id: level
                        required property string modelData
                        readonly property bool sound: modelData === "audio"
                        readonly property real to: sound ? UserSettings.volumeLimit : 1
                        readonly property real value: sound ? AudioState.volume : (BrightnessState.screenOf(panel.output)?.value ?? 100) / 100
                        readonly property bool muted: sound && AudioState.muted
                        readonly property real shown: Math.max(0, Math.min(1, value / to))
                        width: levels.width
                        height: 26
                        Rectangle {
                            id: track
                            width: parent.width - 40
                            height: parent.height
                            radius: panel.rr(height / 2)
                            color: Qt.darker(panel.surface, 1.25)
                            KeyRing { ringColor: panel.accent; shown: panel.keyStop === level.modelData; radius: panel.rr(parent.radius + 3) }
                            Rectangle {
                                id: fill
                                // Never shorter than round: the icon sits in it
                                width: Math.max(parent.height, parent.width * level.shown)
                                height: parent.height
                                radius: parent.radius
                                color: level.muted ? panel.idle : panel.fg
                                Behavior on width { enabled: !levelArea.pressed; NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                                Behavior on color { ColorAnimation { duration: Motion.durNormal } }
                            }
                            // Full volume, where the sound can go past it
                            Rectangle {
                                visible: level.to > 1
                                anchors.verticalCenter: parent.verticalCenter
                                x: parent.width / level.to
                                width: 2
                                height: 10
                                radius: panel.rr(1)
                                color: fill.width > x ? panel.surface : panel.muted
                                opacity: 0.6
                            }
                            Text {
                                textFormat: Text.PlainText
                                x: 7
                                anchors.verticalCenter: parent.verticalCenter
                                text: level.sound ? (level.muted ? "󰝟" : "󰕾") : BrightnessState.glyph(panel.output)
                                color: level.muted ? panel.fg : panel.surface
                                font.family: Type.glyphs
                                font.pixelSize: 14
                            }
                            MouseArea {
                                id: levelArea
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                function valueAt(x: real): real {
                                    return Math.max(0, Math.min(1, x / width)) * level.to;
                                }
                                onPressed: mouse => panel.setLevel(level.modelData, valueAt(mouse.x))
                                onPositionChanged: mouse => panel.setLevel(level.modelData, valueAt(mouse.x))
                                onWheel: wheel => {
                                    const step = (wheel.angleDelta.y > 0 ? 0.05 : -0.05) * level.to;
                                    panel.setLevel(level.modelData, Math.max(0, Math.min(level.to, level.value + step)));
                                }
                            }
                        }
                        // The device it is for: opens its details
                        Text {
                            textFormat: Text.PlainText
                            id: device
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: level.sound ? panel.outputGlyph : (panel.output.startsWith("eDP") ? "󰌢" : "󰍹")
                            color: deviceArea.containsMouse ? panel.fg : panel.muted
                            font.family: Type.glyphs
                            font.pixelSize: 18
                            Behavior on color { ColorAnimation { duration: Motion.durFast } }
                            MouseArea {
                                id: deviceArea
                                anchors.fill: parent
                                anchors.margins: -8
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panel.pageRequested(level.modelData)
                            }
                        }
                    }
                }
            }
        }

        // What plays: its cover, title and artist, and the buttons; nothing playing, nothing
        Rectangle {
            visible: MediaState.hasMedia
            width: panel.contentWidth
            height: 60
            radius: panel.tileRadius
            color: mediaCardArea.containsMouse || panel.keyStop === "media" ? panel.cardHover : panel.surface
            border.color: panel.border
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
            KeyRing { ringColor: panel.accent; shown: panel.keyStop === "media"; radius: panel.rr(parent.radius + 3) }
            // Anywhere but its buttons: the media center
            MouseArea {
                id: mediaCardArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: panel.tabRequested("media")
            }
            RoundedPicture {
                id: cover
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 40
                radius: panel.rr(Math.max(6, panel.tileRadius - 6))
                tint: panel.accent
                color: panel.idle
                source: MediaState.artUrl
                sourceWidth: 96
            }
            Column {
                anchors.left: cover.right
                anchors.leftMargin: 12
                anchors.right: buttons.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    elide: Text.ElideRight
                    text: MediaState.title
                    color: panel.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    font.weight: Type.strong
                }
                Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    visible: text !== ""
                    elide: Text.ElideRight
                    text: MediaState.artist
                    color: panel.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                }
            }
            Row {
                id: buttons
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: [["󰒮", "previous"], ["", "toggle"], ["󰒭", "next"]]
                    Item {
                        id: mediaButton
                        required property var modelData
                        width: 32
                        height: 32
                        Text {
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            text: mediaButton.modelData[1] === "toggle" ? (MediaState.isPlaying ? "󰏤" : "󰐊") : mediaButton.modelData[0]
                            color: mediaArea.containsMouse ? panel.accent : panel.fg
                            opacity: (mediaButton.modelData[1] === "previous" && !MediaState.canPrevious)
                                     || (mediaButton.modelData[1] === "next" && !MediaState.canNext) ? 0.35 : 1
                            font.family: Type.glyphs
                            font.pixelSize: mediaButton.modelData[1] === "toggle" ? 24 : 18
                            Behavior on color { ColorAnimation { duration: Motion.durFast } }
                        }
                        MouseArea {
                            id: mediaArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const what = mediaButton.modelData[1];
                                if (what === "previous") MediaState.previous();
                                else if (what === "next") MediaState.next();
                                else MediaState.togglePlaying();
                            }
                        }
                    }
                }
            }
        }
    }

    // A switch and its name and state: Wi-Fi, Bluetooth, Do Not Disturb, Night Light
    component ToggleRow: Item {
        id: trow
        required property string modelData
        readonly property var info: panel.tileInfo(modelData)
        readonly property bool on: info.on
        readonly property bool hovered: rowArea.containsMouse
        readonly property bool keyed: panel.keyStop === modelData
        property bool hoverable: false
        signal opened()
        Rectangle {
            visible: trow.hoverable
            anchors.fill: parent
            anchors.leftMargin: 5
            anchors.rightMargin: 5
            radius: panel.rr(Math.max(6, panel.tileRadius - 5))
            color: panel.cardHover
            opacity: trow.hovered || trow.keyed ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
            KeyRing { ringColor: panel.accent; shown: trow.keyed; around: 0; radius: panel.rr(parent.radius) }
        }
        MouseArea {
            id: rowArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: trow.opened()
        }
        Rectangle {
            id: knob
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 30
            radius: panel.rr(15)
            color: trow.on ? panel.accent : panel.idle
            Behavior on color { ColorAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            scale: knobArea.pressed ? Motion.scalePress : 1
            Behavior on scale { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
            SwapText {
                anchors.centerIn: parent
                value: trow.info.icon
                color: trow.on ? panel.accentInk : panel.fg
                Behavior on color { ColorAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                font.family: Type.glyphs
                font.pixelSize: 14
            }
            MouseArea {
                id: knobArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: panel.switchTile(trow.modelData)
            }
        }
        Column {
            anchors.left: knob.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Text {
                textFormat: Text.PlainText
                width: parent.width
                elide: Text.ElideRight
                text: trow.info.name
                color: panel.fg
                font.family: Type.sans
                font.pixelSize: Type.body
                font.weight: Type.strong
            }
            // The state: a new one fades in; Do Not Disturb's and Night Light's open while on,
            // the name gliding up to make room
            Item {
                id: stateLine
                readonly property bool wanted: trow.modelData === "network" || trow.modelData === "bluetooth" || trow.on
                property real reveal: wanted ? 1 : 0
                Behavior on reveal { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                width: parent.width
                height: stateText.implicitHeight * reveal
                opacity: reveal
                visible: reveal > 0.01
                SwapText {
                    id: stateText
                    width: parent.width
                    elide: Text.ElideRight
                    // Closing, it keeps what it said; closed, the new state goes in before it opens
                    value: stateLine.wanted ? trow.info.state : ""
                    instant: stateLine.reveal < 0.05
                    color: panel.muted
                    font.family: Type.sans
                    font.pixelSize: Type.caption
                }
            }
        }
    }

    // ---- A detail: the side bar's popover for it, here
    Item {
        id: back
        y: -2
        width: panel.contentWidth
        height: 22
        opacity: panel.page !== "" && panel.shownTab === "panel" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        Row {
            spacing: 8
            anchors.verticalCenter: parent.verticalCenter
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "󰅁"
                color: backArea.containsMouse ? panel.fg : panel.muted
                font.family: Type.glyphs
                font.pixelSize: 13
            }
            Text {
                textFormat: Text.PlainText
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
        y: back.y + back.height + 12
        active: panel.page !== "" && panel.shownTab === "panel"
        opacity: active ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
        // Not sized here: a Loader given a size forces it on the page, which then can't grow
        // (Bluetooth's list, once switched on)
        readonly property real pageWidth: (item as Item)?.width ?? 0
        readonly property real pageHeight: (item as Item)?.height ?? 0
        sourceComponent: ({ audio: audioPage, brightness: brightnessPage, network: networkPage,
                            bluetooth: bluetoothPage, tray: trayPage })[panel.page] ?? null
    }
    }   // tabBody

    // Which tab: a dot each, the one shown a short bar, centred under it all; a click goes there
    Row {
        id: tabDots
        anchors.horizontalCenter: parent.horizontalCenter
        y: tabBody.y + panel.bodyHeight + 16
        spacing: 5
        Repeater {
            model: panel.tabs
            Rectangle {
                id: dot
                required property string modelData
                // While sliding, the tab being chosen
                readonly property bool current: (panel.scrubbing ? panel.tabs[panel.scrubIndex] : panel.tab) === modelData
                width: current ? 14 : 5
                height: 5
                radius: panel.rr(2.5)
                color: current ? panel.fg : panel.muted
                opacity: current ? 1 : dotArea.containsMouse ? 0.8 : 0.45
                Behavior on width { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                MouseArea {
                    id: dotArea
                    anchors.fill: parent
                    anchors.margins: -5
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.tabRequested(dot.modelData)
                }
            }
        }
    }

    // An app's tray menu: drawn here (a platform menu can't be shown by this shell)
    Component {
        id: trayPage
        TrayMenu {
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
        SoundPage {
            host: panel
        }
    }
    Component {
        id: brightnessPage
        BrightnessPage {
            host: panel
            lookAfter: Motion.durSlow + 150   // once the island has grown into it
        }
    }
    Component {
        id: networkPage
        NetworkPage {
            host: panel
        }
    }
    Component {
        id: bluetoothPage
        BluetoothPage {
            host: panel
        }
    }
    // The sound's device: headphones or a speaker, by its name
    readonly property string outputGlyph: /head|bluez|buds|pods/i.test((AudioState.sink?.name ?? "") + " " + (AudioState.sink?.description ?? "")) ? "󰋋" : "󰓃"

    readonly property string nightStart: {
        const m = UserSettings.values.night_start ?? 1200;
        return String(Math.floor(m / 60)).padStart(2, "0") + ":" + String(m % 60).padStart(2, "0");
    }

    // The round button switches; the rest of the tile opens the details
    // What a tile shows: its name, icon, whether it is on, and its state in words
    function tileInfo(id: string): var {
        const all = [
            // On a cable: Ethernet, lit, with the cable's icon
            NetworkState.plugged
                ? { id: "network", name: "Ethernet", icon: "󰈀", on: true, state: "Connected" }
                : { id: "network", name: "Wi-Fi", icon: NetworkState.wifiOn ? "󰖩" : "󰖪", on: NetworkState.wifiOn,
                    state: NetworkState.current?.name ?? (NetworkState.wifiOn ? "Not connected" : "Off") },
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
        // On a cable the round button opens the details: one click shouldn't cut the cable, and
        // turning Wi-Fi off isn't what a lit Ethernet button says
        if (id === "network") NetworkState.plugged ? pageRequested("network") : NetworkState.toggleWifi();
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
