pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import QtQuick.Shapes
import ".."
import "../settings"

// The downloaded wallpapers as a row that scrolls sideways, the one in use outlined and brought
// to the middle; a click (or Enter) puts one on the desktop, with the same fade and one change at
// a time as Settings > Wallpaper (WallpaperLibrary). The row has depth:
// cards shrink and fade into the background the further they are from the middle, following
// the row as it moves. The last card, "Find New", opens Settings > Wallpaper > Find.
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

    // The favorites, by file name, as Settings > Wallpaper keeps them; read here, never written.
    // Starred there, the star shows here at once (the file is watched)
    property var favorites: []
    FileView {
        id: favoritesFile
        path: Quickshell.env("HOME") + "/.config/dotfiles/wallpaper-favorites.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const list = JSON.parse(text()).favorites;
                strip.favorites = Array.isArray(list) ? list.filter(n => typeof n === "string") : [];
            } catch (e) {
                strip.favorites = [];
            }
        }
        onLoadFailed: strip.favorites = []
    }

    readonly property var list: lib.wallpapersList
    readonly property int count: list.length
    readonly property int activeIndex: Math.max(0, list.findIndex(w => w.path === lib.activePath))

    // Each opening shows the one in use, in the middle, with the keys here
    onActiveChanged: {
        if (active) {
            favoritesFile.reload();   // a file made since (a first star) isn't watched yet
            lib.reloadList();
            lib.scan();
            row.currentIndex = activeIndex;
            row.positionViewAtIndex(activeIndex, ListView.Center);
            Qt.callLater(() => row.forceActiveFocus());
        }
    }

    Item {
        id: headerRow
        width: strip.width
        height: 20
        opacity: strip.headerIn
        transform: Translate { y: 6 * (1 - strip.headerIn) }
        Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: "Wallpaper"
            color: strip.fg
            font.family: Type.sans
            font.pixelSize: Type.body
            font.weight: Type.strong
        }
        Text {
            textFormat: Text.PlainText
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: strip.list.length === 0 ? "Nothing downloaded yet" : strip.list.length + " downloaded"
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
        model: strip.count + 1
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
        Keys.onReturnPressed: strip.pick(currentIndex)
        Keys.onEnterPressed: strip.pick(currentIndex)
        Keys.onEscapePressed: strip.done()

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
            readonly property bool finder: index === strip.count   // "Find New"
            readonly property bool inUse: !finder && modelData.path === lib.activePath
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
                color: strip.surface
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
                // A favorite: Settings > Wallpaper's star, on a shade that darkens from the
                // top-right corner and fades out toward the middle (cut to the picture's corners)
                Item {
                    readonly property bool starred: strip.favorites.includes((card.modelData.path ?? "").split("/").pop())
                    anchors.fill: parent
                    anchors.margins: 4 * card.ring
                    opacity: starred ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: roundMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }
                    Shape {
                        id: shade
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeWidth: 0
                            strokeColor: "transparent"
                            fillGradient: RadialGradient {
                                centerX: shade.width
                                centerY: 0
                                centerRadius: 64
                                focalX: centerX
                                focalY: centerY
                                GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.6) }
                                GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.25) }
                                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0) }
                            }
                            PathRectangle { width: shade.width; height: shade.height }
                        }
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 9
                        anchors.topMargin: 7
                        text: "󰓎"
                        color: strip.accent
                        font.family: Type.glyphs
                        font.pixelSize: 13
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
                    opacity: 1 - card.light
                }
                // Chosen with the keys or clicked: a clear line (above the picture, distinct from the picked accent ring)
                Rectangle {
                    anchors.fill: parent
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

    // The keys' choice, kept in the middle of the row
    function choose(i: int): void {
        centre(i);
    }

    // A click's choice, slid to the middle once, eased
    function centre(i: int): void {
        if (i < 0 || i > count) return;
        row.currentIndex = i;
        row.wheelTo = Math.max(row.firstX, Math.min(row.lastX, row.firstX + i * row.slot));
        wheelEase.restart();
    }

    function pick(i: int): void {
        if (i === count) {
            findRequested();
            return;
        }
        const w = list[i];
        if (w) lib.selectWallpaper(w.path);
    }
}
