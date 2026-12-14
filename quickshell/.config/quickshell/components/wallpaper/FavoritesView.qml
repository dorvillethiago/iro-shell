pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../settings"

// The Favorites tab: the starred wallpapers of ~/Wallpapers, newest star first.
// Clicking one switches to it, as in Downloaded.
Item {
    id: favoritesView

    required property WallpaperPage page
    readonly property var items: page.favorites.map(n => page.favoriteWallpapers.find(w => w.filename === n)).filter(w => w)

    Flickable {
        id: list
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: list }
        anchors.fill: parent
        contentWidth: width
        contentHeight: flow.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Flow {
            id: flow
            readonly property int cardWidth: Math.floor((width - spacing) / 2)
            width: parent.width
            spacing: 10
            move: Transition {
                NumberAnimation { properties: "x,y"; duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
            }

            Repeater {
                model: ScriptModel {
                    values: favoritesView.items
                    objectProp: "path"
                }

                WallpaperCard {
                    page: favoritesView.page // qmllint disable incompatible-type
                    width: flow.cardWidth
                    height: Math.round(flow.cardWidth * 9 / 16)
                }
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        anchors.rightMargin: -12   // in the dialog's gutter
        view: list
        theme: favoritesView.page.themeData
    }

    Column {
        anchors.centerIn: parent
        spacing: 6
        visible: favoritesView.items.length === 0
        Label { theme: favoritesView.page.themeData; role: "heading"; anchors.horizontalCenter: parent.horizontalCenter; text: "No favorites yet" }
        Label { theme: favoritesView.page.themeData; role: "caption"; anchors.horizontalCenter: parent.horizontalCenter; text: "Star wallpapers you have to keep them here" }
    }
}
