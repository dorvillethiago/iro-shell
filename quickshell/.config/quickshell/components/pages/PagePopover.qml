pragma ComponentBehavior: Bound
import QtQuick
import ".."

// A page beside the side bar (the frame's and the tab layout's): the island's page in one glass
// card, as tall as it needs; or, for a page built of cards (`bare`: Sound, Wi-Fi, Bluetooth),
// those cards themselves as the glass cards, with nothing around them. It fades in drifting out of the side bar and back as it goes, as
// the other popovers do; while it shows, its page is active (Wi-Fi and Bluetooth look around
// only then). Escape asks to close, after the page had its turn (a password field cancels first).
Item {
    id: popover

    signal requestClose()
    default property alias content: body.data
    property alias cardItem: card
    readonly property PageHost host: PageHost {
        theme: popover.theme
        onDone: popover.requestClose()     // an app's menu entry ran
        cardColor: popover.bare ? Qt.alpha(popover.bgColor, popover.bgOpacity) : surface
        cardBorder: popover.bare ? popover.borderColor : border
    }
    property var theme: ({})
    property color bgColor: Defaults.popoverBackground
    property real bgOpacity: 0.92
    property string glassSource: ""
    property color borderColor: Defaults.border
    property int cornerRadius: 16
    property int internalPadding: 12
    property int maxHeight: 700
    property bool bare: false
    // The page's cards, each given the glass, when bare
    property Item cardColumn: null
    readonly property real pad: bare ? 0 : internalPadding
    readonly property bool animating: openAnim.running || closeAnim.running

    width: card.width
    height: card.height

    function open(): void {
        closeAnim.stop();
        visible = true;
        host.active = true;
        host.trayMenu = false;      // each opening starts on the page, not an app's menu
        host.opened();
        card.opacity = 0;
        card.forceActiveFocus();
        if (Motion.speedFactor === 0) card.opacity = 1;
        else openAnim.restart();
    }
    function close(): void {
        if (!visible || closeAnim.running) return;
        host.active = false;
        openAnim.stop();
        if (Motion.speedFactor === 0) visible = false;
        else closeAnim.restart();
    }
    function closeInstant(): void {
        openAnim.stop();
        closeAnim.stop();
        host.active = false;
        visible = false;
    }

    NumberAnimation { id: openAnim; target: card; property: "opacity"; from: 0; to: 1; duration: Motion.durFast; easing.type: Motion.easeStandard }
    NumberAnimation {
        id: closeAnim
        target: card
        property: "opacity"
        to: 0
        duration: Motion.durFast
        easing.type: Motion.easeStandard
        onFinished: popover.visible = false
    }

    CardShadow { target: card; visible: !popover.bare }
    WallpaperGlass { target: card; source: popover.bare ? "" : popover.glassSource; originX: popover.x; originY: popover.y }
    Rectangle {
        id: card
        x: -8 * (1 - opacity)   // out of the side bar as it fades in, back as it fades out
        width: popover.host.contentWidth + popover.pad * 2
        height: Math.min(popover.maxHeight, body.childrenRect.height + popover.pad * 2)
        radius: popover.cornerRadius
        color: popover.bare ? "transparent" : Qt.alpha(popover.bgColor, popover.bgOpacity)
        border.color: popover.borderColor
        border.width: popover.bare ? 0 : 1
        clip: !popover.bare     // bare, its cards' shadows fall outside it

        // Bare: each of the page's cards gets the frame's shadow and glass, under it
        Repeater {
            model: popover.bare && popover.cardColumn ? popover.cardColumn.children.filter(c => c.radius !== undefined && c.color !== undefined) : []
            Item {
                id: under
                required property Item modelData
                CardShadow { target: under.modelData; via: popover.cardColumn }
                WallpaperGlass { target: under.modelData; via: popover.cardColumn; source: popover.glassSource
                                 originX: popover.x + card.x; originY: popover.y + card.y }
            }
        }
        Keys.onEscapePressed: popover.requestClose()

        MouseArea { anchors.fill: parent }   // or a click on the card closes it

        Item {
            id: body
            x: popover.pad
            y: popover.pad
            width: popover.host.contentWidth
            height: childrenRect.height
        }
    }
}
