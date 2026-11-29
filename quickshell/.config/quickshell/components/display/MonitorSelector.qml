pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

SettingsSection {
    id: section
    required property DisplayPage page
    theme: page.themeData
    title: "Monitors"
    action: SettingsButton { theme: section.page.themeData; icon: "󰑐"; text: "Detect"; onClicked: section.page.refresh() }

    Flow {
        width: parent.width
        spacing: 10
        Repeater {
            model: section.page.displays
            Rectangle {
                id: card
                required property var modelData
                required property int index
                readonly property bool selected: section.page.selectedIndex === index
                readonly property real draft: section.page.draftScales[modelData.name] ?? modelData.scale ?? 1.0
                width: section.page.displays.length > 1 ? (section.width - 10) / 2 : section.width
                height: 62
                radius: section.page.cardRadius
                color: selected || mouse.containsMouse ? section.page.surfaceColor : "transparent"
                border.width: selected ? 2 : 1
                border.color: selected ? section.page.accentColor : section.page.borderColor
                Column {
                    anchors.left: parent.left
                    anchors.right: pill.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: 14
                    spacing: 5
                    Label { theme: section.page.themeData; text: card.modelData.friendly_name || card.modelData.name; font.weight: card.selected ? Type.strong : Font.Normal; width: parent.width }
                    Label { theme: section.page.themeData; role: "caption"; face: "mono"; text: card.modelData.width + " × " + card.modelData.height + ", " + card.modelData.refresh_rate + " Hz"; width: parent.width }
                }
                Badge {
                    id: pill
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    theme: section.page.themeData
                    text: Math.round(card.draft * 100) + "%"
                    face: "mono"
                    highlighted: Math.abs(card.draft - card.modelData.scale) > 0.01
                }
                MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: section.page.selectedIndex = card.index }
            }
        }
    }
}
