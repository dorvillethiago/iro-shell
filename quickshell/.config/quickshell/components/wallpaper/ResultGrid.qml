pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../settings"

// Wallhaven pictures in two columns, for the Search and Favorites tabs. Says when
// its end comes into view, so more can load.
Item {
    id: grid

    required property WallpaperPage page
    property var items: []
    property bool loading: false   // placeholders stand where the next pictures will go
    readonly property Flickable view: list
    signal nearEnd()

    function check(): void {
        if (list.contentHeight > 0 && list.contentY + list.height > list.contentHeight - 400) grid.nearEnd();
    }

    Flickable {
        id: list
        anchors.fill: parent
        contentWidth: width
        contentHeight: flow.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        onContentYChanged: grid.check()

        Flow {
            id: flow
            readonly property int cardWidth: Math.floor((width - spacing) / 2)
            width: parent.width
            spacing: 10
            add: Transition {
                NumberAnimation { properties: "opacity"; from: 0; to: 1; duration: Motion.durNormal }
            }

            Repeater {
                model: ScriptModel {
                    values: grid.items
                    objectProp: "id"
                }

                OnlineCard {
                    page: grid.page // qmllint disable incompatible-type
                    width: flow.cardWidth
                    height: Math.round(flow.cardWidth * 9 / 16)
                    onPicked: (item) => grid.page.previewRequested(item)
                }
            }

            Repeater {
                model: grid.loading ? (grid.items.length === 0 ? 6 : 2) : 0

                Rectangle {
                    id: placeholder
                    required property int index
                    width: flow.cardWidth
                    height: Math.round(flow.cardWidth * 9 / 16)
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
