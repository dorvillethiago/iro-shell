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
        anchors.margins: sidebarPane.page.internalPad + 2
        spacing: 12

        // Sidebar App Header
        Row {
            width: parent.width
            spacing: 10
            height: 28

            Text {
                text: sidebarPane.page.dialogIcon
                font.family: sidebarPane.page.fontFamily
                font.pixelSize: 17
                color: sidebarPane.page.themeData.accent ?? Defaults.accent
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: sidebarPane.page.dialogTitle
                font.family: sidebarPane.page.fontFamily
                font.pixelSize: 14
                font.bold: true
                color: sidebarPane.page.themeData.foreground ?? Defaults.foreground
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // Separator
        Rectangle {
            width: parent.width
            height: 1
            color: sidebarPane.page.themeData.border ?? Defaults.border
        }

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
                    color: isActive ? (sidebarPane.page.themeData.surface_variant ?? Defaults.surfaceVariant) : (tabMouse.containsMouse ? (sidebarPane.page.themeData.surface ?? Defaults.surface) : "transparent")

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        // Active Strip
                        Rectangle {
                            width: 3
                            height: tabItem.isActive ? 18 : 6
                            radius: (sidebarPane.page.themeData.border_radius ?? 16) === 0 ? 0 : 1.5
                            color: sidebarPane.page.themeData.accent ?? Defaults.accent
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: tabItem.isActive ? 1.0 : 0.0

                            Behavior on opacity {
                                NumberAnimation { duration: Motion.durFast }
                            }
                            Behavior on height {
                                NumberAnimation {
                                    duration: Motion.durNormal
                                    easing.type: Motion.easeSpring
                                    easing.overshoot: Motion.overshootBounce
                                }
                            }
                        }

                        // Tab Icon
                        Text {
                            text: tabItem.modelData.icon ?? "\uf013"
                            font.family: sidebarPane.page.fontFamily
                            font.pixelSize: 15
                            color: tabItem.isActive ? (sidebarPane.page.themeData.accent ?? Defaults.accent) : (tabMouse.containsMouse ? (sidebarPane.page.themeData.foreground ?? Defaults.foreground) : (sidebarPane.page.themeData.foreground_muted ?? Defaults.foregroundMuted))
                            anchors.verticalCenter: parent.verticalCenter

                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                        }

                        // Tab Name
                        Text {
                            text: tabItem.modelData.name
                            font.family: sidebarPane.page.fontFamily
                            font.pixelSize: 13
                            font.bold: tabItem.isActive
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
