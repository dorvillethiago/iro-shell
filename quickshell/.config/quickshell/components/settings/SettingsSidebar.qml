pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Icon rail on the left of Settings, each tab named beside it on hover.
// State and actions stay in SettingsDialog; this is its layout.
Rectangle {
    id: sidebarPane

    required property SettingsDialog page
    required property real cardRadius
    color: "transparent"
    topLeftRadius: Math.max(0, sidebarPane.cardRadius - 1)
    bottomLeftRadius: Math.max(0, sidebarPane.cardRadius - 1)
    topRightRadius: 0
    bottomRightRadius: 0

    Behavior on topLeftRadius {
        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }
    Behavior on bottomLeftRadius {
        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }

    Column {
        anchors.fill: parent
        anchors.margins: sidebarPane.page.internalPad
        spacing: 12

        Column {
            width: parent.width
            spacing: 4

            Repeater {
                model: sidebarPane.page.tabs

                Rectangle {
                    id: tabItem
                    required property var modelData
                    width: parent.width
                    height: 38
                    radius: (sidebarPane.page.themeData.border_radius ?? 16) === 0 ? 0 : Math.min(10, Math.round((sidebarPane.page.themeData.border_radius ?? 16) * 0.5))

                    Behavior on radius {
                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                    }

                    readonly property bool isActive: sidebarPane.page.currentTab === modelData.id
                    readonly property color hoverFill: sidebarPane.page.themeData.surface ?? Defaults.surface
                    // Not "transparent" (black): fading from it would pass through a darker shade.
                    color: isActive ? (sidebarPane.page.themeData.surface_variant ?? Defaults.surfaceVariant) : (tabMouse.containsMouse ? hoverFill : Qt.rgba(hoverFill.r, hoverFill.g, hoverFill.b, 0))

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }

                    // Centred by what it draws: a Nerd Font glyph overhangs its cell, each by its own amount.
                    Text {
                        id: tabIcon
                        anchors.centerIn: parent
                        width: 18
                        horizontalAlignment: Text.AlignHCenter
                        TextMetrics { id: ink; font: tabIcon.font; text: tabIcon.text }
                        transform: Translate {
                            x: Math.round(ink.advanceWidth / 2 - ink.tightBoundingRect.x - ink.tightBoundingRect.width / 2)
                        }
                        text: tabItem.modelData.icon ?? "\uf013"
                        font.family: Type.glyphs
                        font.pixelSize: Type.icon
                        color: tabItem.isActive ? (sidebarPane.page.themeData.accent ?? Defaults.accent) : (tabMouse.containsMouse ? (sidebarPane.page.themeData.foreground ?? Defaults.foreground) : (sidebarPane.page.themeData.foreground_muted ?? Defaults.foregroundMuted))

                        Behavior on color {
                            ColorAnimation { duration: Motion.durFast }
                        }
                    }

                    // Its name beside it while the pointer is on it
                    Rectangle {
                        visible: opacity > 0.01
                        opacity: tabMouse.containsMouse ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
                        x: parent.width + sidebarPane.page.internalPad + 8     // past the column's edge
                        anchors.verticalCenter: parent.verticalCenter
                        width: railName.implicitWidth + 20
                        height: 28
                        radius: tabItem.radius
                        color: sidebarPane.page.themeData.surface_variant ?? Defaults.surfaceVariant
                        border.color: sidebarPane.page.themeData.border ?? Defaults.border
                        Text {
                            id: railName
                            anchors.centerIn: parent
                            text: tabItem.modelData.name
                            textFormat: Text.PlainText
                            font.family: Type.sans
                            font.pixelSize: Type.body
                            color: sidebarPane.page.themeData.foreground ?? Defaults.foreground
                        }
                    }

                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            sidebarPane.page.currentTab = tabItem.modelData.id;
                        }
                    }
                }
            }
        }
    }
}
