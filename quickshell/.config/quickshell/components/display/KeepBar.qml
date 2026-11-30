import QtQuick
import ".."
import "../settings"

// Shown instead of the footer while a new mode is tried out.
Item {
    id: bar
    required property DisplayPage page
    height: 38
    opacity: page.trying ? 1 : 0
    visible: opacity > 0.01
    enabled: page.trying
    Behavior on opacity { NumberAnimation { duration: Motion.durFast } }

    Label {
        theme: bar.page.themeData
        anchors.left: parent.left
        anchors.right: buttons.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: bar.page.keepSeconds > 0 ? "Keep these settings? Going back in " + bar.page.keepSeconds + " s" : "Going back…"
    }
    Row {
        id: buttons
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        SettingsButton { theme: bar.page.themeData; height: 32; text: "Keep"; kind: "primary"; onClicked: bar.page.answerTry("keep") }
        // Where Save was: a second click there goes back.
        SettingsButton { theme: bar.page.themeData; height: 32; text: "Go back"; onClicked: bar.page.answerTry("revert") }
    }
}
