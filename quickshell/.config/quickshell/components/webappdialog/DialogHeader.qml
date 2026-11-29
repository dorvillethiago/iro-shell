import QtQuick
import ".."

// Title and close button.
// State and actions stay in CreateWebAppDialog; this is its layout.
Item {
    id: header

    required property CreateWebAppDialog page
    height: 40

    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        Rectangle {
            width: 36
            height: 36
            radius: header.page.iconRadius
            color: Qt.rgba(header.page.accentColor.r, header.page.accentColor.g, header.page.accentColor.b, 0.15)
            anchors.verticalCenter: parent.verticalCenter

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }

            Text {
                anchors.centerIn: parent
                text: "󰖟"
                font.family: header.page.fontFamily
                font.pixelSize: 20
                color: header.page.accentColor
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                text: "Create Web Application"
                font.family: header.page.fontFamily
                font.pixelSize: 15
                font.bold: true
                color: header.page.fgColor
            }

            Text {
                text: "Standalone Chromium window managed by Iro Shell"
                font.family: header.page.fontFamily
                font.pixelSize: 11
                color: header.page.mutedColor
            }
        }
    }

    // Close ✕ button
    Rectangle {
        width: 28
        height: 28
        radius: header.page.themeRadius === 0 ? 0 : 14
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        color: closeMouse.containsMouse ? header.page.surfaceColor : "transparent"

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        Behavior on color {
            ColorAnimation { duration: Motion.durFast }
        }

        Text {
            anchors.centerIn: parent
            text: "✕"
            font.family: header.page.fontFamily
            font.pixelSize: 12
            color: closeMouse.containsMouse ? header.page.fgColor : header.page.mutedColor
        }

        MouseArea {
            id: closeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: header.page.close()
        }
    }
}
