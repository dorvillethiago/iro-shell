pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../settings"

// Wallhaven pictures in two columns, for the Search and Favorites tabs. Says when
// its end comes into view, so more can load. Only the cards near the view exist: each
// holds its picture and two layers, so a long search would otherwise slow down.
Item {
    id: grid

    required property WallpaperPage page
    property var items: []
    property bool loading: false   // placeholders stand where the next pictures will go
    readonly property Flickable view: list
    // How far down it is. A GridView moves its origin as pictures come, so contentY alone isn't it.
    readonly property real scrolled: list.contentY - list.originY
    signal nearEnd()

    readonly property int spacing: 10
    readonly property int cardWidth: Math.floor((width - spacing) / 2)
    readonly property int cardHeight: Math.round(cardWidth * 9 / 16)

    function check(): void {
        if (list.contentHeight > 0 && grid.scrolled + list.height > list.contentHeight - 400) grid.nearEnd();
    }

    // Scrolls as near to `y` as there is room for, once what's waiting is laid out (else the
    // layout moves the origin after). Says whether it got there.
    function scrollTo(y: real): bool {
        list.forceLayout();
        const room = Math.max(0, list.contentHeight - list.height);
        list.contentY = list.originY + Math.min(y, room);
        return room >= y;
    }

    GridView {
        id: list
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: list }
        // A cell is a card and the gap after it; the last column's gap lies past the edge.
        width: parent.width + grid.spacing
        height: parent.height
        cellWidth: grid.cardWidth + grid.spacing
        cellHeight: grid.cardHeight + grid.spacing
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: Math.max(0, height)   // a screen's worth above and below, ready before it shows
        currentIndex: -1
        keyNavigationEnabled: false
        onContentYChanged: grid.check()

        model: ScriptModel {
            values: grid.items
            objectProp: "id"
        }

        delegate: OnlineCard {
            page: grid.page // qmllint disable incompatible-type
            width: grid.cardWidth
            height: grid.cardHeight
            onPicked: (item) => grid.page.previewRequested(item)
        }

        populate: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.durNormal }
        }
        add: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.durNormal }
        }

        footer: Flow {
            width: list.width
            spacing: grid.spacing

            Repeater {
                model: grid.loading ? (grid.items.length === 0 ? 6 : 2) : 0

                Rectangle {
                    id: placeholder
                    required property int index
                    width: grid.cardWidth
                    height: grid.cardHeight
                    radius: grid.page.cardRadius
                    color: grid.page.themeData.surface_variant ?? Defaults.surfaceVariant
                    // A slow pulse, one card a little after the other.
                    SequentialAnimation on opacity {
                        loops: Animation.Infinite
                        running: Motion.speedFactor !== 0
                        PauseAnimation { duration: placeholder.index % 2 * 160 }
                        NumberAnimation { from: 1; to: 0.45; duration: Motion.durSlow * 2; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 0.45; to: 1; duration: Motion.durSlow * 2; easing.type: Easing.InOutSine }
                    }
                }
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        anchors.rightMargin: -12   // in the dialog's gutter
        view: list
        theme: grid.page.themeData
    }
}
