pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import ".."
import "../settings"

// The island's inbox tab: the notifications (Clear All, Do Not Disturb; each one a card with its
// app's picture, its time, its text, a picture it brings and its actions, dismissed by the × on
// hover), and under them the tray's apps in one capsule. A right click on an app shows its menu
// here, in a card, with the way back.
Item {
    id: page

    required property var host       // the control panel: its colours, sizes and the tray's state

    // Arriving: the header, the newest notification, the others sliding down out of a stack
    // under it, then the tray's apps
    property bool active: true
    property int lead: 70
    Arrival { id: arrival; shown: page.active; lead: page.lead }
    // Open and all there: what comes and goes now moves. While `folding`, the island follows
    readonly property bool folds: active && visible && !menuShown && arrival.t === arrival.length && Motion.speedFactor > 0
    readonly property bool folding: foldAnim.running
    onNotesChanged: quietWait.duration = folds && notes.length === 0 ? 1.4 * Motion.durNormal : 0

    property var notes: Notifications.notificationList    // tests give stand-ins
    readonly property alias noteList: list // scrolls by the wheel itself, when it is long

    // The list or an app's menu: one fades out, the other in with a small drop
    // (set, never bound: a binding would switch it before the fade could)
    property bool menuShown: false
    Component.onCompleted: menuShown = host.trayMenu
    Connections {
        target: page.host
        function onTrayMenuChanged() {
            if (page.host.trayMenu === page.menuShown)
                return;
            if (!page.visible) {
                swap.stop();
                page.menuShown = page.host.trayMenu;
                page.opacity = 1;
                drop.y = 0;
            } else {
                swap.restart();
            }
        }
    }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: page; property: "opacity"; to: 0; duration: Motion.durInstant; easing.type: Motion.easeExit }
        PropertyAction { target: page; property: "menuShown"; value: page.host.trayMenu }
        PropertyAction { target: drop; property: "y"; value: -4 }
        ParallelAnimation {
            NumberAnimation { target: page; property: "opacity"; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
            NumberAnimation { target: drop; property: "y"; to: 0; duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
    }
    transform: Translate { id: drop }

    // ---- The keys (the island's inbox). Up and Down bring a ring and move it through the header,
    // the notifications and the tray's apps; Left and Right along a row (a notification's
    // actions, the apps). Enter does it (a notification's own action, an app opens), Space too,
    // or shows an app's menu; Delete dismisses a notification. Down
    // from the last row takes the ring away, as Escape does. In a menu: its own keys, and Escape
    // or Left back out. False for a key it leaves to what shows it.
    property string keyId: ""
    function noteActions(n): var {
        return (n?.actions ?? []).filter(a => a && (a.text ?? "") !== "" && a.identifier !== "default").slice(0, 3);
    }
    readonly property var keyRows: {
        const rows = [(notes.length > 0 ? ["clear"] : []).concat(["dnd"])];
        for (let i = 0; i < notes.length; i++)
            rows.push(["note:" + i].concat(noteActions(notes[i]).map((a, n) => "note:" + i + ":" + n)));
        if (host.trayApps.length > 0) rows.push(host.trayApps.map((a, j) => "app:" + j));
        return rows;
    }
    property int keyRow: -1     // the row the ring was on, to stay near it when that row goes
    onKeyRowsChanged: {
        if (keyId === "" || keyRows.some(r => r.includes(keyId))) return;
        const r = Math.max(0, Math.min(keyRows.length - 1, keyRow));
        keyId = keyRows[r][0];
    }
    onKeyIdChanged: {
        keyRow = keyRows.findIndex(r => r.includes(keyId));
        const m = /^note:(\d+)/.exec(keyId);
        if (m) list.positionViewAtIndex(Number(m[1]), ListView.Contain);
    }
    onVisibleChanged: if (!visible) keyId = ""
    property string keyBeforeMenu: ""
    function key(event): bool {
        const k = event.key;
        if (menuShown) {
            const menu = menuLoader.item as TrayMenu;
            if (k === Qt.Key_Escape || ((k === Qt.Key_Left || k === Qt.Key_Backspace) && !(menu?.key(k) ?? false))) {
                host.trayMenu = false;
                keyId = keyBeforeMenu;
                return true;
            }
            if (k !== Qt.Key_Left && k !== Qt.Key_Backspace) menu?.key(k);
            return true;
        }
        if (k === Qt.Key_Escape) {
            if (keyId === "") return false;
            keyId = "";
            return true;
        }
        if (k === Qt.Key_Up || k === Qt.Key_Down) {
            const last = keyId === "" || keyRows[keyRows.length - 1].includes(keyId);
            if (k === Qt.Key_Up || !last) moveKey(0, k === Qt.Key_Up ? -1 : 1);
            else if (!event.isAutoRepeat) keyId === "" ? moveKey(0, 1) : keyId = "";    // held down, it stops at the last
            return true;
        }
        if (keyId === "") return false;
        if (k === Qt.Key_Left || k === Qt.Key_Right) {
            moveKey(k === Qt.Key_Left ? -1 : 1, 0);
            return true;
        }
        const note = /^note:(\d+)/.exec(keyId);
        if ((k === Qt.Key_Delete || k === Qt.Key_Backspace) && note) {
            Notifications.dismiss(notes[Number(note[1])]);
            return true;
        }
        if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
            actKey(k === Qt.Key_Space);
            return true;
        }
        return false;
    }
    function moveKey(dx: int, dy: int): void {
        const rows = keyRows;
        if (keyId === "") {
            const first = rows.length > 1 ? 1 : 0;
            keyId = dy > 0 ? rows[first][0] : rows[rows.length - 1][0];
            return;
        }
        const r = rows.findIndex(row => row.includes(keyId));
        const c = rows[r].indexOf(keyId);
        if (dy !== 0) {
            const next = rows[Math.max(0, Math.min(rows.length - 1, r + dy))];
            keyId = next[Math.min(c, next.length - 1)];
        } else {
            keyId = rows[r][Math.max(0, Math.min(rows[r].length - 1, c + dx))];
        }
    }
    function actKey(space: bool): void {
        const parts = keyId.split(":");
        if (keyId === "clear") Notifications.dismissAll();
        else if (keyId === "dnd") Notifications.toggleDnd();
        else if (parts[0] === "note") {
            const n = notes[Number(parts[1])];
            const action = parts.length > 2 ? noteActions(n)[Number(parts[2])] : (n?.actions ?? []).find(a => a?.identifier === "default");
            if (action) Notifications.invokeAction(n, action);
        } else if (parts[0] === "app") {
            const item = host.trayApps[Number(parts[1])];
            if (!item) return;
            if ((space || item.onlyMenu) && item.hasMenu) {
                keyBeforeMenu = keyId;
                host.trayItem = item;
                host.trayMenu = true;
            } else if (!space) {
                item.activate();
            }
        }
    }
    readonly property color urgent: host.theme.urgent ?? Defaults.urgent
    readonly property color faint: Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.1)

    implicitWidth: 380      // a little wider than the control center, like the music
    implicitHeight: menuShown ? menuView.y + menuView.height : fold.y + fold.height + (tray.visible ? 16 + tray.height : 0)
    width: implicitWidth
    height: implicitHeight

    // "4m", "1h", "Now": the time since, short
    property int tick: 0
    Timer {
        interval: 30000
        repeat: true
        running: page.visible && page.notes.length > 0
        onTriggered: page.tick++
    }
    function since(n: var): string {
        void tick;
        const t = Notifications.formatRelativeTime(Notifications.timestamps[n?.id]);
        return t === "Just now" ? "Now" : t.replace(/ ago$/, "");
    }

    // ---- Notifications, Clear All, Do Not Disturb
    Item {
        id: head
        visible: !page.menuShown
        opacity: arrival.at(45, 210)
        transform: Translate { y: 6 * (1 - arrival.at(45, 210)) }
        width: parent.width
        height: 28
        Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: "Notifications"
            color: page.host.fg
            font.family: Type.sans
            font.pixelSize: Type.body
            font.weight: Type.strong
        }
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                visible: page.notes.length > 0
                text: "Clear All"
                color: clearArea.containsMouse ? page.host.fg : page.host.muted
                font.family: Type.sans
                font.pixelSize: Type.caption
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                KeyRing { shown: page.keyId === "clear"; around: 6; radius: page.host.rr(8); ringColor: page.host.accent }
                MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Notifications.dismissAll()
                }
            }
            Rectangle {
                width: 28
                height: 28
                radius: page.host.rr(14)
                color: Notifications.dnd ? page.host.accent : dndArea.containsMouse ? page.host.filmHover : page.host.film
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                SwapText {
                    anchors.centerIn: parent
                    value: Notifications.dnd ? "󰂛" : "󰂚"
                    color: Notifications.dnd ? page.host.accentInk : page.host.fg
                    font.family: Type.glyphs
                    font.pixelSize: 14
                    Behavior on color { ColorAnimation { duration: Motion.durFast } }
                }
                KeyRing { shown: page.keyId === "dnd"; radius: page.host.rr(17); ringColor: page.host.accent }
                MouseArea {
                    id: dndArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Notifications.toggleDnd()
                }
            }
        }
    }

    // ---- The cards; none: why it is quiet. It fades in and out, and its words change with a drop
    Item {
        id: quiet
        objectName: "inboxQuiet"
        readonly property bool shown: !page.menuShown && list.count === 0       // the list's count: after onNotesChanged
        y: head.height + 10
        width: parent.width
        height: 64
        property real on: shown ? 1 : 0
        opacity: on * arrival.at(80, 210)
        visible: on > 0.01
        // Set as it starts: after a Clear All the cards go first
        Behavior on on {
            SequentialAnimation {
                PauseAnimation { id: quietWait }
                NumberAnimation { duration: quiet.shown ? Motion.durNormal : Motion.durFast; easing.type: Motion.easeStandard }
            }
        }
        SwapText {
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            value: Notifications.dnd ? "Do Not Disturb is on" : "No notifications"
            color: page.host.muted
            font.pixelSize: Type.caption
        }
    }
    // The list in its frame, which takes the height
    Item {
        id: fold
        visible: !page.menuShown
        y: head.height + 10
        width: parent.width
        clip: true
        // One less, or one more: it closes the gap, and the island with it (`folding`)
        readonly property real full: page.notes.length === 0 ? 64 : Math.min(list.contentHeight, list.height)
        height: 64
        Component.onCompleted: height = full
        onFullChanged: {
            if (foldAnim.running && foldAnim.to === full) return;
            foldAnim.stop();
            if (!page.folds) {
                height = full;
                return;
            }
            foldAnim.to = full;
            foldAnim.easing.type = page.notes.length === 0 ? Motion.easeInOut : Motion.easeEmphasized;
            foldAnim.start();
        }
        NumberAnimation { id: foldAnim; target: fold; property: "height"; duration: Motion.durFold }

        Timer { id: covering; interval: 1.5 * Motion.durFold }
        ListView {
            id: list
            width: parent.width
            height: 380             // fixed: a change of it would cut short a card on its way out
            spacing: 8
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            displaced: Transition { NumberAnimation { property: "y"; duration: page.folds ? Motion.durFold : 0; easing.type: Motion.easeEmphasized } }
            // Only keeps a dismissed card until it has gone; it goes by itself (`leave`), for now and
            // then the list forgets one, which would stay in view
            remove: Transition { NumberAnimation { property: "kept"; to: 1; duration: page.folds ? 1.4 * Motion.durFold : 0 } }
            model: ScriptModel { values: page.notes }     // by which: the cards that stay keep their places
            layer.enabled: contentHeight > height
            layer.effect: ScrollFade { view: list }

            delegate: Rectangle {
                id: note
                required property var modelData
                required property int index
                readonly property bool keyed: page.keyId === "note:" + index
                readonly property string image: modelData?.image ?? ""
                readonly property string appIcon: modelData?.appIcon ?? ""
                // A picture it brings goes beside the text; without an app icon it is the icon
                readonly property bool thumb: image !== "" && appIcon !== ""
                readonly property var actions: (modelData?.actions ?? []).filter(a => a && (a.text ?? "") !== "" && a.identifier !== "default")
                property int place: 0       // where it stands, or stood when it was dismissed
                onIndexChanged: if (index >= 0) place = index
                Component.onCompleted: place = index
                readonly property int late: Math.min(place, 4)
                readonly property real down: arrival.at(130, 320)
                z: leaving && !together ? -100 : -place  // stacked: the newest on top
                opacity: (place === 0 ? arrival.at(50, 110) : arrival.at(130 + 30 * late, 200)) * there
                scale: 1 - 0.05 * (late * (1 - down) + (together ? late : place > 0 ? 1 : 0) * gone)
                transform: Translate { y: -0.9 * (1 - note.down) * Math.max(0, note.y - list.contentY) - note.back * note.gone }

                // Dismissed, it slides back under the one above while it fades; all at once, they
                // gather under the newest, which goes last.
                property real kept: 0
                property bool leaving: false
                property bool together: false
                property real gone: 0
                property real there: 1
                property real back: 0
                enabled: !leaving
                ListView.onRemove: {
                    together = page.notes.length === 0;
                    back = together ? Math.max(0, y - list.contentY) : place === 0 ? 0 : height - 6;
                    leaving = true;
                    covering.restart();
                    if (page.folds) leave.start();
                    else there = 0;
                }
                ListView.onAdd: if (page.folds) come.start()
                ParallelAnimation {
                    id: leave
                    NumberAnimation { target: note; property: "gone"; to: 1; duration: Motion.durFold; easing.type: note.together ? Motion.easeInOut : Motion.easeEmphasized }
                    SequentialAnimation {
                        PauseAnimation { duration: !note.together ? 0 : note.place === 0 ? 1.6 * Motion.durInstant : Motion.durInstant }
                        NumberAnimation { target: note; property: "there"; to: 0; duration: 0.8 * Motion.durNormal; easing.type: Motion.easeExit }
                    }
                }
                NumberAnimation { id: come; target: note; property: "there"; from: 0; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard }
                width: list.width
                height: body.height + 24
                radius: page.host.tileRadius
                color: noteArea.containsMouse || keyed ? page.host.filmHover : page.host.film
                border.color: modelData?.urgency === 2 ? page.urgent : page.host.filmEdge
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                // The card is see-through: while cards slide under each other, the island's own
                // colour lies behind each, so none shows through the one over it
                Rectangle {
                    id: backing
                    objectName: "noteBacking"
                    z: -1
                    visible: note.down < 1 || covering.running
                    anchors.fill: parent
                    radius: parent.radius
                    // where the card stands now, on its way or not
                    readonly property real depth: note.y - list.contentY - 0.9 * (1 - note.down) * Math.max(0, note.y - list.contentY) - note.back * note.gone
                    gradient: Gradient {
                        GradientStop { position: 0; color: page.host.behind(list, backing.depth) }
                        GradientStop { position: 1; color: page.host.behind(list, backing.depth + note.height) }
                    }
                }
                KeyRing { shown: note.keyed; around: 0; radius: parent.radius; ringColor: page.host.accent }

                MouseArea {
                    id: noteArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }

                RoundedPicture {
                    id: icon
                    x: 12
                    y: 12
                    width: 32
                    height: 32
                    radius: page.host.rr(Math.max(6, page.host.tileRadius - 8))
                    color: page.faint
                    inset: note.thumb || note.image === "" ? 5 : 0
                    source: Notifications.resolveIcon(note.appIcon, note.thumb ? "" : note.image)
                    Text {
                        textFormat: Text.PlainText
                        visible: icon.status !== Image.Ready
                        anchors.centerIn: parent
                        text: "󰂚"
                        color: page.host.muted
                        font.family: Type.glyphs
                        font.pixelSize: 14
                    }
                }

                Column {
                    id: body
                    x: icon.x + icon.width + 12
                    y: 12
                    width: note.width - x - 12 - (note.thumb ? shot.width + 12 : 0)
                    spacing: 2
                    Item {
                        width: parent.width
                        height: title.height
                        Text {
                            id: title
                            width: parent.width - when.width - 8
                            text: note.modelData?.summary || note.modelData?.appName || ""
                            textFormat: Text.PlainText   // a sender's markup could fetch pictures from the web
                            color: page.host.fg
                            font.family: Type.sans
                            font.pixelSize: Type.body
                            font.weight: Type.strong
                            elide: Text.ElideRight
                        }
                        // The time; on hover, the × that dismisses it
                        Item {
                            id: when
                            anchors.right: parent.right
                            width: Math.max(stamp.implicitWidth, 16)
                            height: title.height
                            Text {
                                textFormat: Text.PlainText
                                id: stamp
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: page.since(note.modelData)
                                color: page.host.muted
                                font.family: Type.sans
                                font.pixelSize: Type.caption
                                opacity: noteArea.containsMouse || closeArea.containsMouse ? 0 : 1
                                Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                            }
                            Text {
                                textFormat: Text.PlainText
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰅖"
                                color: closeArea.containsMouse ? page.host.fg : page.host.muted
                                font.family: Type.glyphs
                                font.pixelSize: 14
                                opacity: 1 - stamp.opacity
                            }
                            MouseArea {
                                id: closeArea
                                anchors.fill: parent
                                anchors.margins: -6
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Notifications.dismiss(note.modelData)
                            }
                        }
                    }
                    Text {
                        width: parent.width
                        visible: text !== ""
                        text: Notifications.safeMarkup(note.modelData?.body ?? "")
                        textFormat: Text.StyledText
                        color: page.host.muted
                        font.family: Type.sans
                        font.pixelSize: Type.caption
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        lineHeight: 1.1
                    }
                    Row {
                        visible: note.actions.length > 0
                        topPadding: 8
                        spacing: 6
                        Repeater {
                            model: note.actions.slice(0, 3)
                            Rectangle {
                                id: pill
                                required property var modelData
                                required property int index
                                width: label.implicitWidth + 24
                                height: 28
                                radius: page.host.rr(14)
                                color: pillArea.containsMouse ? Qt.rgba(page.host.fg.r, page.host.fg.g, page.host.fg.b, 0.16) : page.faint
                                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                                Text {
                                    id: label
                                    anchors.centerIn: parent
                                    text: pill.modelData.text
                                    textFormat: Text.PlainText   // a sender's markup could fetch pictures from the web
                                    color: page.host.fg
                                    font.family: Type.sans
                                    font.pixelSize: Type.caption
                                    font.weight: Type.strong
                                }
                                KeyRing { shown: page.keyId === "note:" + note.index + ":" + pill.index; radius: page.host.rr(17); ringColor: page.host.accent }
                                MouseArea {
                                    id: pillArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notifications.invokeAction(note.modelData, pill.modelData)
                                }
                            }
                        }
                    }
                }

                RoundedPicture {
                    id: shot
                    visible: note.thumb
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 12
                    width: 58
                    height: 40
                    radius: page.host.rr(Math.max(4, page.host.tileRadius - 10))
                    color: page.faint
                    source: note.thumb ? Notifications.resolveIcon("", note.image) : ""
                    sourceWidth: 128
                }
            }
        }
    }

    // ---- The tray's apps, in one capsule: one app with its name; one that asks for attention
    // with a dot. A click opens it, a middle click does its second thing, a right click its menu.
    Rectangle {
        id: tray
        readonly property real k: arrival.at(120 + 50 * Math.min(3, page.notes.length), 210)
        opacity: k
        transform: Translate { y: 6 * (1 - tray.k) }
        visible: !page.menuShown && page.host.trayApps.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: fold.y + fold.height + 16
        width: apps.implicitWidth + 12
        height: 40
        radius: page.host.rr(20)
        color: page.host.film
        border.color: page.host.filmEdge
        readonly property bool single: page.host.trayApps.length === 1

        Row {
            id: apps
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: page.host.trayApps
                Rectangle {
                    id: app
                    required property var modelData
                    required property int index
                    readonly property string name: modelData.tooltipTitle || modelData.title || modelData.id || ""
                    width: tray.single ? appName.x + appName.implicitWidth + 12 : 30
                    height: 30
                    radius: page.host.rr(15)
                    // The ring reaches over the next app, which would cover its edge
                    readonly property bool keyed: page.keyId === "app:" + index
                    z: keyed ? 2 : appRing.visible ? 1 : 0
                    color: "transparent"
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: page.host.filmHover
                        opacity: appArea.containsMouse || app.keyed ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                    }
                    Image {
                        id: appIcon
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        sourceSize: Qt.size(36, 36)
                        source: app.modelData.icon ?? ""
                    }
                    Rectangle {
                        visible: app.modelData.status === Status.NeedsAttention
                        x: appIcon.x + appIcon.width - 4
                        y: appIcon.y - 2
                        width: 7
                        height: 7
                        radius: page.host.rr(3.5)
                        color: page.host.accent
                        border.width: 1
                        border.color: page.host.surface
                    }
                    Text {
                        id: appName
                        visible: tray.single
                        x: appIcon.x + appIcon.width + 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: app.name
                        textFormat: Text.PlainText   // a sender's markup could fetch pictures from the web
                        color: page.host.fg
                        font.family: Type.sans
                        font.pixelSize: Type.caption
                    }
                    KeyRing { id: appRing; shown: app.keyed; radius: page.host.rr(18); ringColor: page.host.accent }
                    MouseArea {
                        id: appArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            const item = app.modelData;
                            if (mouse.button === Qt.MiddleButton) {
                                item.secondaryActivate();
                            } else if (mouse.button === Qt.RightButton || item.onlyMenu) {
                                if (item.hasMenu) {
                                    page.host.trayItem = item;
                                    page.host.trayMenu = true;
                                }
                            } else {
                                item.activate();
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- An app's menu: its name with the way back, the menu in a card
    Item {
        id: menuHead
        opacity: arrival.at(45, 210)
        visible: page.menuShown
        width: parent.width
        height: 24
        Row {
            spacing: 10
            anchors.verticalCenter: parent.verticalCenter
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "󰅁"
                color: backArea.containsMouse ? page.host.fg : page.host.muted
                font.family: Type.glyphs
                font.pixelSize: 15
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: page.host.trayItem?.tooltipTitle || page.host.trayItem?.title || page.host.trayItem?.id || ""
                textFormat: Text.PlainText   // a sender's markup could fetch pictures from the web
                color: page.host.fg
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
            onClicked: page.host.trayMenu = false
        }
    }
    Rectangle {
        id: menuView
        opacity: arrival.at(80, 210)
        visible: page.menuShown
        y: menuHead.height + 12
        width: parent.width
        height: menuLoader.height + 12
        radius: page.host.tileRadius
        color: page.host.film
        border.color: page.host.filmEdge
        Loader {
            id: menuLoader
            x: 6
            y: 6
            active: (page.host.trayMenu || page.menuShown) && page.host.trayItem !== null && page.visible
            sourceComponent: TrayMenu {
                width: menuView.width - 12
                item: page.host.trayItem
                maxHeight: 400
                showTitle: false
                fgColor: page.host.fg
                mutedColor: page.host.muted
                accentColor: page.host.accent
                hoverColor: page.host.filmHover
                borderColor: page.host.border
                onDone: page.host.done()
            }
        }
    }
}
