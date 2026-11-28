import QtQuick
import ".."

// "Wallpapers" label and count, with the Folder and Rescan buttons.
// State and actions stay in WallpaperPage; this is its layout.
Item {
    id: sectionHeader

    required property WallpaperPage page
    height: 26

    // Left: Section Category & Count
    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        Text {
            text: "WALLPAPERS"
            font.family: sectionHeader.page.fontFamily
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 0.8
            color: sectionHeader.page.themeData.foreground_muted ?? Defaults.foregroundMuted
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        Text {
            text: "•  " + sectionHeader.page.wallpapersList.length + " available"
            font.family: sectionHeader.page.fontFamily
            font.pixelSize: 10
            font.bold: true
            color: sectionHeader.page.themeData.accent ?? Defaults.accent
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }
    }

    // Right: In-Content Action Buttons (Open Folder & Rescan)
    Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        // Open ~/Wallpapers Folder Button
        Rectangle {
            width: folderRow.implicitWidth + 14
            height: 26
            radius: sectionHeader.page.badgeRadius
            color: folderMouse.containsMouse ? (sectionHeader.page.themeData.surface_variant ?? Defaults.surfaceVariant) : "transparent"
            border.width: 1
            border.color: folderMouse.containsMouse ? (sectionHeader.page.themeData.foreground_muted ?? Defaults.foregroundMuted) : (sectionHeader.page.themeData.border ?? Defaults.border)

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }
            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }

            Row {
                id: folderRow
                anchors.centerIn: parent
                spacing: 5

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰉋"
                    font.family: sectionHeader.page.fontFamily
                    font.pixelSize: 12
                    color: folderMouse.containsMouse ? (sectionHeader.page.themeData.accent ?? Defaults.accent) : (sectionHeader.page.themeData.foreground ?? Defaults.foreground)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Folder"
                    font.family: sectionHeader.page.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: folderMouse.containsMouse ? (sectionHeader.page.themeData.accent ?? Defaults.accent) : (sectionHeader.page.themeData.foreground ?? Defaults.foreground)
                }
            }

            MouseArea {
                id: folderMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sectionHeader.page.openFolder()
            }
        }

        // Rescan / Refresh Button
        Rectangle {
            width: 26
            height: 26
            radius: sectionHeader.page.badgeRadius
            color: refreshMouse.containsMouse ? (sectionHeader.page.themeData.surface_variant ?? Defaults.surfaceVariant) : "transparent"
            border.width: 1
            border.color: refreshMouse.containsMouse ? (sectionHeader.page.themeData.foreground_muted ?? Defaults.foregroundMuted) : (sectionHeader.page.themeData.border ?? Defaults.border)

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }
            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }

            Text {
                anchors.centerIn: parent
                text: "󰑐"
                font.family: sectionHeader.page.fontFamily
                font.pixelSize: 12
                color: sectionHeader.page.isRefreshing ? (sectionHeader.page.themeData.accent ?? Defaults.accent) : (refreshMouse.containsMouse ? (sectionHeader.page.themeData.accent ?? Defaults.accent) : (sectionHeader.page.themeData.foreground ?? Defaults.foreground))
                rotation: sectionHeader.page.isRefreshing ? 360 : 0
                Behavior on rotation {
                    NumberAnimation { duration: 600; easing.type: Easing.Linear }
                }
            }

            MouseArea {
                id: refreshMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: sectionHeader.page.refresh()
            }
        }
    }
}
