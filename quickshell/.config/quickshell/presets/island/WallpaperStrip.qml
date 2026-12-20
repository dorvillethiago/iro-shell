pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "../../components"
import "../../components/settings"

// The downloaded wallpapers as a row that scrolls sideways, the one in use outlined and brought
// to the middle; a click (or Enter) puts one on the desktop, with the same fade and one change at
// a time as Settings > Wallpaper (WallpaperLibrary). Its name shows below.
Item {
    id: strip

    property bool active: false
    property var theme: ({})
    // The theme's corners at 0: every corner here square, not only the big ones
    readonly property bool square: (theme.container_radius ?? 16) === 0
    function rr(r: real): real { return square ? 0 : r; }
    signal done()

    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property color surface: theme.surface_variant ?? Defaults.surfaceVariant
    readonly property int cardRadius: square ? 0 : Math.max(6, Math.min(16, theme.container_radius ?? 16))
    readonly property alias library: lib   // for the tests
    readonly property alias wheelRow: row  // scrolls by the wheel itself

    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

    implicitWidth: 680
    implicitHeight: headerRow.height + 14 + 122 + 12 + 16

    WallpaperLibrary {
        id: lib
        themeData: strip.theme
    }

    readonly property var list: lib.wallpapersList
    readonly property int count: list.length
    readonly property int activeIndex: Math.max(0, list.findIndex(w => w.path === lib.activePath))

    // Each opening shows the one in use, in the middle, with the keys here
    onActiveChanged: {
        if (active) {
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
        y: headerRow.height + 14 - lift
        width: strip.width
        // A card's height, and room above it to rise into
        readonly property int lift: 5
        height: 122 + lift
        orientation: ListView.Horizontal
        spacing: 14
        clip: true
        // By count, each card reading its own entry: the library hands over a new list after a
        // change, and a new model would send the row back to its start
        // (through `count`, which only changes with the number: handing a ListView the same
        // number again still starts it over)
        model: strip.count
        // No range for the keys' choice: it would pull the row back to it on any change (a pick),
        // wherever the wheel had taken it. The keys bring their choice into view themselves.
        highlightRangeMode: ListView.NoHighlightRange
        boundsBehavior: Flickable.StopAtBounds
        layer.enabled: true
        layer.effect: ScrollFade {
            view: row
            horizontal: true
        }
        Keys.onLeftPressed: strip.choose(currentIndex - 1)
        Keys.onRightPressed: strip.choose(currentIndex + 1)
        Keys.onReturnPressed: strip.pick(currentIndex)
        Keys.onEnterPressed: strip.pick(currentIndex)
        Keys.onEscapePressed: strip.done()

        // The wheel scrolls it sideways, eased; the pointer resting on a picture doesn't move it.
        // It takes only up and down (a WheelHandler's own direction): a sideways slide goes on to
        // the panel, through the tabs
        property int hoveredIndex: -1
        property real wheelTo: 0
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const d = event.angleDelta.y;
                const from = wheelEase.running ? row.wheelTo : row.contentX;
                row.wheelTo = Math.max(row.originX, Math.min(row.originX + row.contentWidth - row.width, from - d));
                wheelEase.restart();
            }
        }
        NumberAnimation {
            id: wheelEase
            target: row
            property: "contentX"
            to: row.wheelTo
            duration: Motion.durNormal
            easing.type: Motion.easeStandard
        }

        // A card rises a little under the pointer (room above for it); the one in use is ringed
        // in the accent, the ring and the picture's step in from it easing in and out
        delegate: Item {
            id: card
            required property int index
            readonly property var modelData: strip.list[index] ?? ({})
            readonly property bool inUse: modelData.path === lib.activePath
            readonly property bool current: ListView.isCurrentItem
            readonly property bool hovered: row.hoveredIndex === index
            property real ring: inUse ? 1 : 0
            Behavior on ring { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            property real lift: hovered ? row.lift : 0
            Behavior on lift { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
            width: 216
            height: row.height
            opacity: lib.changing && !inUse ? 0.6 : 1
            Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

            Rectangle {
                id: face
                y: row.lift - card.lift
                width: parent.width
                height: 122
                radius: strip.cardRadius
                color: strip.surface
                // Pointed at or chosen with the keys: a faint line
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(strip.fg.r, strip.fg.g, strip.fg.b, 0.4)
                    opacity: (card.current || card.hovered) ? 1 - card.ring : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }
                }
                Image {
                    anchors.fill: parent
                    anchors.margins: 4 * card.ring
                    source: card.modelData.thumb ? "file://" + card.modelData.thumb : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 432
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
            }
            MouseArea {
                anchors.fill: face
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: row.hoveredIndex = card.index
                onExited: if (row.hoveredIndex === card.index) row.hoveredIndex = -1
                onClicked: {
                    strip.centre(card.index);
                    strip.pick(card.index);
                }
            }
        }
    }

    Text {
        textFormat: Text.PlainText
        y: row.y + row.height + 12
        width: strip.width
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideMiddle
        // the one under the pointer, else the one chosen by the keys
        text: strip.list[row.hoveredIndex >= 0 ? row.hoveredIndex : row.currentIndex]?.name ?? ""
        color: strip.fg
        font.family: Type.sans
        font.pixelSize: Type.caption
    }

    // The keys' choice, brought into view, eased
    function choose(i: int): void {
        if (i < 0 || i >= list.length) return;
        row.currentIndex = i;
        const x = row.originX + i * (216 + row.spacing);
        const to = Math.max(row.originX, Math.min(row.originX + row.contentWidth - row.width,
                   Math.min(Math.max(row.contentX, x + 216 - row.width + 24), x - 24)));
        row.wheelTo = to;
        wheelEase.restart();
    }

    // A click's choice, slid to the middle once, eased (as far as the ends allow)
    function centre(i: int): void {
        if (i < 0 || i >= list.length) return;
        row.currentIndex = i;
        const x = row.originX + i * (216 + row.spacing);
        row.wheelTo = Math.max(row.originX, Math.min(row.originX + row.contentWidth - row.width, x + 108 - row.width / 2));
        wheelEase.restart();
    }

    function pick(i: int): void {
        const w = list[i];
        if (w) lib.selectWallpaper(w.path);
    }
}
