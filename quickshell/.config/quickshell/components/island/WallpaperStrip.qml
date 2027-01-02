pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import ".."
import "../settings"
import "../wallpaper"

// The downloaded wallpapers as a row that scrolls sideways, the one in use outlined and brought
// to the middle; a click (or Enter) puts one on the desktop, with the same fade and one change at
// a time as Settings > Wallpaper (WallpaperLibrary). The row has depth:
// cards shrink and fade into the background the further they are from the middle, following
// the row as it moves. The last card, "Find New", opens Settings > Wallpaper > Find. With
// collections, the row holds those first, as stacks, and a click or Enter goes into one.
Item {
    id: strip

    property bool active: false
    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    signal done()
    signal findRequested()

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property color bg: theme.background ?? Defaults.background
    // A card's size: small enough that a third of the second neighbour each side shows
    readonly property int cardWidth: 204
    readonly property int cardHeight: 115
    readonly property int cardRadius: square ? 0 : Math.max(6, Math.min(16, theme.container_radius ?? 16))
    readonly property alias library: lib   // for the tests
    readonly property alias wheelRow: row  // scrolls by the wheel itself

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    // It leaves as a whole and arrives part by part: the header once the island is wide enough for
    // it, the cards from the middle outward
    Behavior on opacity { id: fade; NumberAnimation { duration: fade.targetValue === 0 ? Motion.durFast : 0 } }
    property int lead: 70
    Arrival { id: arrival; shown: strip.active; lead: strip.lead }
    readonly property real headerIn: arrival.at(120 - arrival.led, 210)

    implicitWidth: 680
    implicitHeight: headerRow.height + 14 + cardHeight + 16

    WallpaperLibrary {
        id: lib
        themeData: strip.theme
    }

    // The collections, shared with Settings > Wallpaper. With any, the row starts
    // at them, each a stack; one opened shows its pictures, and Escape goes back. Without, it is
    // the pictures, as `inside` All.
    WallpaperCollections { id: store }
    readonly property alias collections: store
    readonly property bool sorted: store.list.length > 0
    property bool inside: false
    property string name: ""          // the one opened; "" for All
    readonly property bool choosing: sorted && !inside     // the row holds the collections
    onSortedChanged: if (active) home()
    readonly property bool gone: inside && name !== "" && store.find(name) === null     // deleted meanwhile
    onGoneChanged: if (gone) home()

    function fileOf(path: string): string { return path.split("/").pop(); }
    function picturesOf(name: string): var {
        const names = store.find(name)?.pictures ?? [];
        return names.map(n => lib.wallpapersList.find(w => fileOf(w.path) === n)).filter(w => w);
    }
    readonly property var folders: [{ name: "All", pictures: lib.wallpapersList }]
        .concat(store.list.map(c => ({ name: c.name, pictures: picturesOf(c.name) })))
    readonly property var list: choosing ? folders : inside && name !== "" ? picturesOf(name) : lib.wallpapersList
    readonly property int count: list.length
    readonly property bool finds: !sorted || choosing      // "Find New" at the end
    readonly property int activeIndex: choosing ? 0 : Math.max(0, list.findIndex(w => w.path === lib.activePath))

    // Where the last wallpaper was picked, to start there again while it is still the one in use
    property string pickedFrom: ""
    property bool picked: false
    function startFolder(): int {
        const on = fileOf(lib.activePath), has = c => c.pictures.includes(on);
        if (picked && pickedFrom === "") return 0;
        const last = store.list.findIndex(c => c.name === pickedFrom && has(c));
        return 1 + (last >= 0 ? last : store.list.findIndex(has));
    }
    function home(): void {
        turn.stop();
        away = 0;
        inside = false;
        name = "";
        show(sorted ? startFolder() : activeIndex);
    }
    function show(i: int): void {
        wheelEase.stop();
        row.currentIndex = i;
        row.positionViewAtIndex(i, ListView.Center);
    }

    // Into a collection and back: what shows goes, a little nearer or further, and the next comes
    // in from the middle outward, as the tab does
    property real away: 0
    readonly property bool turning: turn.running
    SequentialAnimation {
        id: turn
        property bool into: true
        property string to: ""
        NumberAnimation { target: strip; property: "away"; to: 1; duration: Motion.durFast; easing.type: Motion.easeExit }
        ScriptAction {
            script: {
                const from = strip.name;
                strip.name = turn.to;
                strip.inside = turn.into;
                strip.show(turn.into ? strip.activeIndex : from === "" ? 0 : 1 + store.list.findIndex(c => c.name === from));
                arrival.again();
                strip.away = 0;
            }
        }
    }
    function enter(i: int): void {
        if (turning || !choosing || i < 0 || i >= count) return;
        turn.into = true;
        turn.to = i === 0 ? "" : store.list[i - 1].name;
        turn.start();
    }
    // One step back; false at the first level
    function back(): bool {
        if (turning) return true;
        if (!sorted || !inside) return false;
        turn.into = false;
        turn.to = "";
        turn.start();
        return true;
    }

    // Each opening starts at the collections, or shows the one in use, in the middle, with the keys here
    onActiveChanged: {
        if (active) {
            store.reload();   // a file made since (the first collection) isn't watched yet
            lib.reloadList();
            lib.scan();
            WallpaperSharing.sync();
            home();
            Qt.callLater(() => row.forceActiveFocus());
        }
    }

    Item {
        id: headerRow
        width: strip.width
        height: 20
        opacity: strip.headerIn * (1 - strip.away)
        transform: Translate { y: 6 * (1 - strip.headerIn) }
        Item {
            id: wayBack
            readonly property bool shown: strip.sorted && strip.inside
            height: parent.height
            width: title.x + title.implicitWidth + amount.width + 8
            Text {
                visible: wayBack.shown
                anchors.verticalCenter: parent.verticalCenter
                x: -3
                text: "󰅁"
                color: backMouse.containsMouse ? strip.fg : strip.muted
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                font.family: Type.glyphs
                font.pixelSize: Type.icon
            }
            Text {
                id: title
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                x: wayBack.shown ? 14 : 0
                text: !wayBack.shown ? "Wallpaper" : strip.name === "" ? "All" : strip.name
                color: strip.fg
                font.family: Type.sans
                font.pixelSize: Type.body
                font.weight: Type.strong
            }
            Text {
                id: amount
                visible: wayBack.shown
                anchors.left: title.right
                anchors.leftMargin: 6
                anchors.baseline: title.baseline
                text: String(strip.count)
                color: strip.muted
                font.family: Type.sans
                font.pixelSize: Type.caption
            }
            MouseArea {
                id: backMouse
                anchors.fill: parent
                anchors.margins: -6
                enabled: wayBack.shown
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: strip.back()
            }
        }
        // In a collection: whether the wallpaper changes by itself to one of its pictures
        Row {
            id: turns
            readonly property bool on: store.rotates !== null && store.rotates === strip.name
            readonly property string often: ({ hour: "Every hour", day: "Every day", week: "Every week" })[UserSettings.values.wallpaper_every ?? "day"] ?? ""
            readonly property color ink: on ? strip.accent : turnsMouse.containsMouse ? strip.fg : strip.muted
            visible: strip.sorted && strip.inside
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "󰑐"
                color: turns.ink
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                font.family: Type.glyphs
                font.pixelSize: 13
            }
            Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: turns.on ? turns.often : "Change " + turns.often.toLowerCase()
                color: turns.ink
                Behavior on color { ColorAnimation { duration: Motion.durFast } }
                font.family: Type.sans
                font.pixelSize: Type.caption
            }
        }
        MouseArea {
            id: turnsMouse
            objectName: "turns"
            anchors.fill: turns
            anchors.margins: -6
            enabled: turns.visible
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (!strip.turning) store.rotate(strip.name)
        }
        Text {
            textFormat: Text.PlainText
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: strip.choosing ? store.list.length + (store.list.length === 1 ? " collection" : " collections")
                : strip.sorted ? "" : strip.count === 0 ? "Nothing downloaded yet" : strip.count + " downloaded"
            color: strip.muted
            font.family: Type.sans
            font.pixelSize: Type.caption
        }
    }

    ListView {
        id: row
        y: headerRow.height + 14
        width: strip.width
        height: strip.cardHeight
        opacity: 1 - strip.away
        scale: 1 + (turn.into ? 0.05 : -0.05) * strip.away
        readonly property int slot: strip.cardWidth + spacing
        // Room at both ends, so the first and last cards can sit in the middle too
        leftMargin: (width - strip.cardWidth) / 2
        rightMargin: leftMargin
        readonly property real firstX: originX - leftMargin
        readonly property real lastX: Math.max(firstX, originX + contentWidth + rightMargin - width)
        orientation: ListView.Horizontal
        spacing: 14
        clip: true
        // By count, each card reading its own entry: the library hands over a new list after a
        // change, and a new model would send the row back to its start
        // (through `count`, which only changes with the number: handing a ListView the same
        // number again still starts it over)
        // One more than the pictures: "Find New", at the end
        model: strip.count + (strip.finds ? 1 : 0)
        // No range for the keys' choice: it would pull the row back to it on any change (a pick),
        // wherever the wheel had taken it. The keys bring their choice into view themselves.
        highlightRangeMode: ListView.NoHighlightRange
        boundsBehavior: Flickable.StopAtBounds
        // The cards are drawn closer in than they stand: without a card's room more at each end, the
        // outer ones would vanish while still in view, and blink as the row settles
        displayMarginBeginning: slot
        displayMarginEnd: slot
        layer.enabled: true
        layer.effect: ScrollFade {
            view: row
            horizontal: true
        }
        // Up steps to the next picture and Down back; Left and Right go on to the panel, which changes
        // tabs with them as on every other tab (the row's own arrow keys are off for that)
        keyNavigationEnabled: false
        Keys.onUpPressed: strip.choose(currentIndex + 1)
        Keys.onDownPressed: strip.choose(currentIndex - 1)
        // Held down, it goes into a collection and stops there
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) strip.pick(currentIndex); }
        Keys.onEnterPressed: event => { if (!event.isAutoRepeat) strip.pick(currentIndex); }
        Keys.onEscapePressed: event => { if (!strip.back() && !event.isAutoRepeat) strip.done(); }

        // The wheel scrolls it sideways, eased; the pointer resting on a picture doesn't move it.
        // It takes only up and down (a WheelHandler's own direction): a sideways slide goes on to
        // the panel, through the tabs
        property real wheelTo: 0
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const d = event.angleDelta.y;
                const from = wheelEase.running ? row.wheelTo : row.contentX;
                row.wheelTo = Math.max(row.firstX, Math.min(row.lastX, from - d));
                wheelEase.restart();
            }
        }
        NumberAnimation {
            id: wheelEase
            target: row
            property: "contentX"
            to: row.wheelTo
            duration: Motion.durNormal
            easing.type: Motion.easeSpring
            easing.overshoot: 0.9
        }

        // The card ready to select (chosen with the keys or clicked) has a faint outline; the one
        // in use is ringed in the accent, the ring and the picture's step in from it easing in and
        // out. Depth: by its distance from the middle, in cards, each one is drawn smaller, closer
        // in (so the gaps stay even) and faded toward the background
        delegate: Item {
            id: card
            required property int index
            readonly property var modelData: strip.list[index] ?? ({})
            readonly property bool finder: strip.finds && index === strip.count   // "Find New"
            readonly property bool folder: strip.choosing && !finder
            readonly property bool inUse: !finder && !folder && modelData.path === lib.activePath
            readonly property bool current: ListView.isCurrentItem
            property real ring: inUse ? 1 : 0
            Behavior on ring { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            readonly property real away: (x + width / 2 - row.contentX - row.width / 2) / row.slot
            readonly property real near: Math.min(Math.abs(away), 1)
            readonly property real far: Math.max(0, Math.min(Math.abs(away), 2) - 1)
            readonly property real size: 1 - 0.26 * near - 0.14 * far
            // "Find New" stays lighter, to be noticed beside a single wallpaper
            readonly property real light: finder ? 1 - 0.25 * near - 0.2 * far : 1 - 0.5 * near - 0.18 * far
            // How much the cards between here and the middle have shrunk, in cards
            readonly property real shrunk: {
                const u = Math.abs(away);
                if (u <= 1) return 0.13 * u * u;
                if (u <= 2) return 0.13 + 0.26 * (u - 1) + 0.07 * (u - 1) * (u - 1);
                return 0.46 + 0.4 * (u - 2);
            }
            width: strip.cardWidth
            height: row.height
            z: -Math.abs(away)
            opacity: lib.changing && !inUse && !finder ? 0.6 : 1
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

            Rectangle {
                id: face
                x: (card.away > 0 ? -1 : 1) * row.slot * card.shrunk
                // Arriving, it comes forward from further back
                readonly property real k: arrival.at(30 + 48 * Math.min(3, Math.abs(card.away)), 260)
                scale: card.size * (0.84 + 0.16 * k)
                opacity: k
                width: parent.width
                height: strip.cardHeight
                radius: strip.cardRadius
                color: card.folder ? "transparent" : strip.surface
                // A collection, drawn whole before it fades: what is behind would show through the front
                Loader {
                    anchors.fill: parent
                    active: card.folder
                    opacity: card.light
                    layer.enabled: active
                    layer.smooth: true
                    sourceComponent: CollectionStack {
                        theme: strip.theme
                        name: card.modelData.name ?? ""
                        pictures: card.modelData.pictures ?? []
                        rotates: store.rotates !== null && store.rotates === (card.index === 0 ? "" : name)
                        radius: strip.cardRadius
                    }
                }
                Image {
                    anchors.fill: parent
                    anchors.margins: 4 * card.ring
                    source: card.modelData.thumb ? "file://" + card.modelData.thumb : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: strip.cardWidth * 2
                    asynchronous: true
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: roundMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }
                }
                // The picture's rounded corners
                Item {
                    id: roundMask
                    anchors.fill: parent
                    anchors.margins: 4 * card.ring
                    visible: false
                    layer.enabled: true
                    Rectangle {
                        anchors.fill: parent
                        radius: strip.rr(Math.max(0, strip.cardRadius - 4 * card.ring))
                    }
                }
                Column {
                    visible: card.finder
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        textFormat: Text.PlainText
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "󰍉"
                        color: strip.fg
                        font.family: Type.glyphs
                        font.pixelSize: 20
                    }
                    Text {
                        textFormat: Text.PlainText
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Find New"
                        color: strip.fg
                        font.family: Type.sans
                        font.pixelSize: Type.body
                        font.weight: Type.strong
                    }
                }
                // Further from the middle: faded toward the background (under the outline and ring)
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: strip.bg
                    opacity: card.folder ? 0 : 1 - card.light
                }
                // Chosen with the keys or clicked: a clear line (above the picture, distinct from the picked accent ring)
                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: card.folder ? 13 : 0    // the stack's front
                    radius: parent.radius
                    color: "transparent"
                    border.width: 2
                    border.color: Qt.rgba(strip.fg.r, strip.fg.g, strip.fg.b, 0.85)
                    opacity: card.current ? 1 - card.ring : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                }
                // The ring: the accent, drawn in
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "transparent"
                    border.width: 2
                    border.color: strip.accent
                    opacity: card.ring
                    visible: opacity > 0
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        strip.centre(card.index);
                        strip.pick(card.index);
                    }
                }
            }
        }
    }

    Text {
        anchors.centerIn: row
        visible: strip.inside && strip.sorted && strip.count === 0
        opacity: row.opacity * strip.headerIn
        text: "Nothing in it. The folder on a wallpaper in Settings puts it here"
        color: strip.muted
        font.family: Type.sans
        font.pixelSize: Type.caption
    }

    // The keys' choice, kept in the middle of the row
    function choose(i: int): void {
        centre(i);
    }

    // A click's choice, slid to the middle once, eased
    function centre(i: int): void {
        if (i < 0 || i >= row.count) return;
        row.currentIndex = i;
        row.wheelTo = Math.max(row.firstX, Math.min(row.lastX, row.firstX + i * row.slot));
        wheelEase.restart();
    }

    function pick(i: int): void {
        if (turning) return;
        if (finds && i === count) {
            findRequested();
        } else if (choosing) {
            enter(i);
        } else if (list[i]) {
            picked = sorted;
            pickedFrom = name;
            lib.selectWallpaper(list[i].path);
        }
    }
}
