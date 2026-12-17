pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// The Wallpaper page's tabs: names with counts, the chosen one underlined in the accent.
Item {
    id: tabs

    required property var theme
    // [{ id, name, count, hidden }]; a count below 0 isn't shown, and a hidden tab folds away.
    // The tabs stay the same items while their counts change, so one can fold in and out.
    property var model: []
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

        Repeater {
            model: tabs.model.length

            Item {
                id: tab
                required property int index
                readonly property var modelData: tabs.model[index] ?? ({})
                readonly property bool chosen: tabs.current === modelData.id
                readonly property bool hidden: modelData.hidden === true
                readonly property int gap: index > 0 ? 26 : 0   // before it, folding with it
                readonly property int full: gap + name.implicitWidth + (count.visible ? count.width + 8 : 0)
                width: hidden ? 0 : full
                height: row.height
                clip: true
                visible: width > 0
                Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                Label {
                    id: name
                    theme: tabs.theme
                    x: tab.gap
                    y: 7
                    opacity: tab.hidden ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                    text: tab.modelData.name
                    muted: !tab.chosen && !mouse.containsMouse
                    font.weight: tab.chosen ? Type.strong : Font.Normal
                }

                Rectangle {
                    id: count
                    visible: (tab.modelData.count ?? -1) >= 0
                    x: tab.gap + name.implicitWidth + 8
                    opacity: name.opacity
                    anchors.verticalCenter: name.verticalCenter   // on the name's middle, whatever its size
                    height: 18
                    width: countText.implicitWidth + 12
                    radius: (tabs.theme.border_radius ?? 16) === 0 ? 0 : 9
                    color: tabs.theme.surface_variant ?? Defaults.surfaceVariant
                    Label { id: countText; theme: tabs.theme; role: "badge"; muted: true; anchors.centerIn: parent; text: String(tab.modelData.count ?? 0) }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    anchors.leftMargin: tab.gap
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: tabs.chosen(tab.modelData.id)
                }
            }
        }
    }

    // One line under the chosen tab, moving to the next one.
    Rectangle {
        readonly property var target: {   // a tab, with its gap
            for (let i = 0; i < row.children.length; i++) {
                const c = row.children[i];
                if (c.chosen) return c;
            }
            return null;
        }
        visible: target !== null
        anchors.bottom: parent.bottom
        x: (target?.x ?? 0) + (target?.gap ?? 0)
        width: (target?.width ?? 0) - (target?.gap ?? 0)
        height: 2
        radius: 1
        color: tabs.theme.accent ?? Defaults.accent
        Behavior on x { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
        Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
    }
}
