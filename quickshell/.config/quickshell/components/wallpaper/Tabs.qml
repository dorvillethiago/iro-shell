pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// The Wallpaper page's tabs: names with counts, the chosen one underlined in the accent.
Item {
    id: tabs

    required property var theme
    property var model: []        // [{ id, name, count }]; a count below 0 isn't shown
    property string current: ""
    signal chosen(string id)

    implicitHeight: 38

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: tabs.theme.border ?? Defaults.border
    }

    Row {
        id: row
        height: parent.height
        spacing: 26

        Repeater {
            model: tabs.model

            Item {
                id: tab
                required property var modelData
                readonly property bool chosen: tabs.current === modelData.id
                width: name.implicitWidth + (count.visible ? count.width + 8 : 0)
                height: row.height

                Label {
                    id: name
                    theme: tabs.theme
                    y: 7
                    text: tab.modelData.name
                    muted: !tab.chosen && !mouse.containsMouse
                    font.weight: tab.chosen ? Type.strong : Font.Normal
                }

                Rectangle {
                    id: count
                    visible: (tab.modelData.count ?? -1) >= 0
                    x: name.implicitWidth + 8
                    y: 8
                    height: 18
                    width: countText.implicitWidth + 12
                    radius: (tabs.theme.border_radius ?? 16) === 0 ? 0 : 9
                    color: tabs.theme.surface_variant ?? Defaults.surfaceVariant
                    Label { id: countText; theme: tabs.theme; role: "badge"; muted: true; anchors.centerIn: parent; text: String(tab.modelData.count ?? 0) }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: tabs.chosen(tab.modelData.id)
                }
            }
        }
    }

    // One line under the chosen tab, moving to the next one.
    Rectangle {
        readonly property Item target: {
            for (let i = 0; i < row.children.length; i++) {
                const c = row.children[i];
                if (c.chosen) return c;
            }
            return null;
        }
        visible: target !== null
        anchors.bottom: parent.bottom
        x: target?.x ?? 0
        width: target?.width ?? 0
        height: 2
        radius: 1
        color: tabs.theme.accent ?? Defaults.accent
        Behavior on x { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
    }
}
