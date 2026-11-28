import QtQuick
import ".."

// Validation and `webapp add` errors.
// State and actions stay in CreateWebAppDialog; this is its layout.
Rectangle {
    id: errorStrip

    required property CreateWebAppDialog page
    height: errorStrip.page.errorMessage !== "" ? errorCol.implicitHeight + 14 : 0
    radius: errorStrip.page.inputRadius
    color: Qt.rgba(errorStrip.page.urgentColor.r, errorStrip.page.urgentColor.g, errorStrip.page.urgentColor.b, 0.15)
    border.width: 1
    border.color: errorStrip.page.urgentColor
    clip: true
    visible: height > 0

    Behavior on radius {
        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }
    Behavior on height {
        NumberAnimation { duration: Motion.durFast }
    }

    Row {
        id: errorCol
        anchors.centerIn: parent
        spacing: 8

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "󰅚"
            font.family: errorStrip.page.fontFamily
            font.pixelSize: 14
            color: errorStrip.page.urgentColor
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: errorStrip.page.errorMessage
            font.family: errorStrip.page.fontFamily
            font.pixelSize: 11
            color: errorStrip.page.urgentColor
        }
    }
}
