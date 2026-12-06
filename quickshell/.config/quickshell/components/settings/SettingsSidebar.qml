pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Navigation list on the left.
// State and actions stay in SettingsDialog; this is its layout.
Rectangle {
    id: sidebarPane

    required property SettingsDialog page
    required property real cardRadius
    color: sidebarPane.page.themeData.background ?? Defaults.background
    topLeftRadius: Math.max(0, sidebarPane.cardRadius - 1)
    bottomLeftRadius: Math.max(0, sidebarPane.cardRadius - 1)
    topRightRadius: 0
    bottomRightRadius: 0

    Behavior on color {
        ColorAnimation { duration: Motion.durFast }
    }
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

        // Navigation Category List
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

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 10

                        // Tab Icon
                        Text {
                            width: 18
                            horizontalAlignment: Text.AlignHCenter
                            text: tabItem.modelData.icon ?? "\uf013"
                            font.family: Type.glyphs
                            font.pixelSize: Type.icon
                            color: tabItem.isActive ? (sidebarPane.page.themeData.accent ?? Defaults.accent) : (tabMouse.containsMouse ? (sidebarPane.page.themeData.foreground ?? Defaults.foreground) : (sidebarPane.page.themeData.foreground_muted ?? Defaults.foregroundMuted))
                            anchors.verticalCenter: parent.verticalCenter

                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                        }

                        // Tab Name
                        Text {
                            text: tabItem.modelData.name
                            font.family: Type.sans
                            font.pixelSize: Type.heading
                            font.weight: tabItem.isActive ? Type.strong : Font.Normal
                            color: tabItem.isActive ? (sidebarPane.page.themeData.foreground ?? Defaults.foreground) : (tabMouse.containsMouse ? (sidebarPane.page.themeData.foreground ?? Defaults.foreground) : (sidebarPane.page.themeData.foreground_muted ?? Defaults.foregroundMuted))
                            anchors.verticalCenter: parent.verticalCenter

                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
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
