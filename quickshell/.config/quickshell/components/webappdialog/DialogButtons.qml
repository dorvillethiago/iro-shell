import QtQuick
import ".."

// Cancel and Install buttons.
// State and actions stay in CreateWebAppDialog; this is its layout.
Item {
    id: buttonRow

    required property CreateWebAppDialog page
    height: 36

    Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        // Cancel Button
        Rectangle {
            width: cancelText.implicitWidth + 24
            height: 34
            radius: buttonRow.page.buttonRadius
            color: cancelMouse.containsMouse ? buttonRow.page.surfaceColor : "transparent"
            border.width: 1
            border.color: buttonRow.page.borderColor

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }
            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }

            Text {
                id: cancelText
                anchors.centerIn: parent
                text: "Cancel"
                font.family: buttonRow.page.fontFamily
                font.pixelSize: 12
                color: buttonRow.page.fgColor
            }

            MouseArea {
                id: cancelMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: buttonRow.page.close()
            }
        }

        // Submit & Install Button
        Rectangle {
            id: submitBtn
            readonly property bool canSubmit: buttonRow.page.appName.trim().length > 0 && buttonRow.page.appUrl.trim().length > 0 && !buttonRow.page.isExecuting
            width: submitBtnRow.implicitWidth + 24
            height: 34
            radius: buttonRow.page.buttonRadius
            color: canSubmit
                   ? (submitMouse.containsMouse ? Qt.lighter(buttonRow.page.accentColor, 1.1) : buttonRow.page.accentColor)
                   : Qt.rgba(buttonRow.page.mutedColor.r, buttonRow.page.mutedColor.g, buttonRow.page.mutedColor.b, 0.25)

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }
            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }

            Row {
                id: submitBtnRow
                anchors.centerIn: parent
                spacing: 6

                Text {
                    visible: buttonRow.page.isExecuting
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰑐"
                    font.family: buttonRow.page.fontFamily
                    font.pixelSize: 12
                    color: Defaults.accentText
                    rotation: buttonRow.page.isExecuting ? 360 : 0
                    Behavior on rotation {
                        NumberAnimation { duration: 800; loops: Animation.Infinite }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: buttonRow.page.isExecuting ? "Installing..." : "Install & Register"
                    font.family: buttonRow.page.fontFamily
                    font.pixelSize: 12
                    font.bold: true
                    color: submitBtn.canSubmit ? Defaults.accentText : buttonRow.page.mutedColor
                }
            }

            MouseArea {
                id: submitMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: submitBtn.canSubmit ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                    if (submitBtn.canSubmit) {
                        buttonRow.page.submit();
                    }
                }
            }
        }
    }
}
