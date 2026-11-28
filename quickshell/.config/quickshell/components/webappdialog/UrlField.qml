import QtQuick
import ".."

// Application URL input.
// State and actions stay in CreateWebAppDialog; this is its layout.
Column {
    id: urlRow

    required property CreateWebAppDialog page

    function focusUrl(): void {
        urlField.forceActiveFocus();
    }

    spacing: 4

    Row {
        spacing: 4
        Text {
            text: "Application URL"
            font.family: urlRow.page.fontFamily
            font.pixelSize: 11
            font.bold: true
            color: urlRow.page.fgColor
        }
        Text {
            text: "*"
            font.family: urlRow.page.fontFamily
            font.pixelSize: 11
            font.bold: true
            color: urlRow.page.urgentColor
        }
    }

    Rectangle {
        width: parent.width
        height: 36
        radius: urlRow.page.inputRadius
        color: Qt.rgba(0, 0, 0, 0.25)
        border.width: 1
        border.color: urlField.activeFocus ? urlRow.page.accentColor : urlRow.page.borderColor

        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }
        Behavior on border.color {
            ColorAnimation { duration: Motion.durFast }
        }

        TextInput {
            id: urlField
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            font.family: urlRow.page.fontFamily
            font.pixelSize: 12
            color: urlRow.page.fgColor
            selectByMouse: true
            text: urlRow.page.appUrl
            onTextChanged: urlRow.page.appUrl = text
            Keys.onReturnPressed: urlRow.page.submit()

            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                text: "https://www.figma.com"
                font.family: urlRow.page.fontFamily
                font.pixelSize: 12
                color: Qt.rgba(urlRow.page.mutedColor.r, urlRow.page.mutedColor.g, urlRow.page.mutedColor.b, 0.4)
                visible: !urlField.text && !urlField.activeFocus
            }
        }
    }
}
