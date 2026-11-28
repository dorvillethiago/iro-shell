import QtQuick
import ".."

// Shared or isolated Chromium profile.
// State and actions stay in CreateWebAppDialog; this is its layout.
Column {
    id: profileSelector

    required property CreateWebAppDialog page
    spacing: 6

    Text {
        text: "Chromium Profile Mode"
        font.family: profileSelector.page.fontFamily
        font.pixelSize: 11
        font.bold: true
        color: profileSelector.page.fgColor
    }

    Row {
        width: parent.width
        spacing: 8

        // Shared Profile Card
        Rectangle {
            width: Math.round((parent.width - 8) * 0.5)
            height: 52
            radius: profileSelector.page.inputRadius
            color: !profileSelector.page.isIsolated
                   ? Qt.rgba(profileSelector.page.accentColor.r, profileSelector.page.accentColor.g, profileSelector.page.accentColor.b, 0.12)
                   : profileSelector.page.surfaceColor
            border.width: 1
            border.color: !profileSelector.page.isIsolated ? profileSelector.page.accentColor : profileSelector.page.borderColor

            Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
            Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 8

                Rectangle {
                    width: 16
                    height: 16
                    radius: profileSelector.page.themeRadius === 0 ? 0 : 8
                    anchors.verticalCenter: parent.verticalCenter
                    border.width: 1
                    border.color: !profileSelector.page.isIsolated ? profileSelector.page.accentColor : profileSelector.page.mutedColor
                    color: "transparent"

                    Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                    Rectangle {
                        width: 8
                        height: 8
                        radius: profileSelector.page.themeRadius === 0 ? 0 : 4
                        anchors.centerIn: parent
                        color: profileSelector.page.accentColor
                        visible: !profileSelector.page.isIsolated

                        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        text: "Shared Profile"
                        font.family: profileSelector.page.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: !profileSelector.page.isIsolated ? profileSelector.page.fgColor : profileSelector.page.mutedColor
                    }

                    Text {
                        text: "Shares logins & cookies"
                        font.family: profileSelector.page.fontFamily
                        font.pixelSize: 10
                        color: profileSelector.page.mutedColor
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: profileSelector.page.isIsolated = false
            }
        }

        // Isolated Profile Card
        Rectangle {
            width: Math.round((parent.width - 8) * 0.5)
            height: 52
            radius: profileSelector.page.inputRadius
            color: profileSelector.page.isIsolated
                   ? Qt.rgba(profileSelector.page.accentColor.r, profileSelector.page.accentColor.g, profileSelector.page.accentColor.b, 0.12)
                   : profileSelector.page.surfaceColor
            border.width: 1
            border.color: profileSelector.page.isIsolated ? profileSelector.page.accentColor : profileSelector.page.borderColor

            Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
            Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 8

                Rectangle {
                    width: 16
                    height: 16
                    radius: profileSelector.page.themeRadius === 0 ? 0 : 8
                    anchors.verticalCenter: parent.verticalCenter
                    border.width: 1
                    border.color: profileSelector.page.isIsolated ? profileSelector.page.accentColor : profileSelector.page.mutedColor
                    color: "transparent"

                    Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                    Rectangle {
                        width: 8
                        height: 8
                        radius: profileSelector.page.themeRadius === 0 ? 0 : 4
                        anchors.centerIn: parent
                        color: profileSelector.page.accentColor
                        visible: profileSelector.page.isIsolated

                        Behavior on radius { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        text: "Isolated Profile"
                        font.family: profileSelector.page.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: profileSelector.page.isIsolated ? profileSelector.page.fgColor : profileSelector.page.mutedColor
                    }

                    Text {
                        text: "Separate cookies & cache"
                        font.family: profileSelector.page.fontFamily
                        font.pixelSize: 10
                        color: profileSelector.page.mutedColor
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: profileSelector.page.isIsolated = true
            }
        }
    }
}
