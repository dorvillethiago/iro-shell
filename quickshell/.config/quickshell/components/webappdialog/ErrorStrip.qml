import QtQuick
import ".."
import "../settings"

// Validation and `webapp add` errors.
// State and actions stay in CreateWebAppDialog; this is its layout.
Rectangle {
    id: errorStrip

    required property CreateWebAppDialog page
    height: errorStrip.page.errorMessage !== "" ? errorText.implicitHeight + 16 : 0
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

    Label {
        id: errorText
        theme: errorStrip.page.themeData
        anchors.centerIn: parent
        width: parent.width - 24
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: errorStrip.page.errorMessage
        color: errorStrip.page.urgentColor
    }
}
