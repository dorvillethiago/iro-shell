import QtQuick
import ".."

// Identifier and display name inputs.
// State and actions stay in CreateWebAppDialog; this is its layout.
Row {
    id: identityRow

    required property CreateWebAppDialog page

    function focusName(): void {
        nameField.forceActiveFocus();
    }

    spacing: 12

    // Identifier Field
    Column {
        width: Math.round((parent.width - 12) * 0.48)
        spacing: 4

        Row {
            spacing: 4
            Text {
                text: "Identifier"
                font.family: identityRow.page.fontFamily
                font.pixelSize: 11
                font.bold: true
                color: identityRow.page.fgColor
            }
            Text {
                text: "*"
                font.family: identityRow.page.fontFamily
                font.pixelSize: 11
                font.bold: true
                color: identityRow.page.urgentColor
            }
        }

        Rectangle {
            width: parent.width
            height: 36
            radius: identityRow.page.inputRadius
            color: Qt.rgba(0, 0, 0, 0.25)
            border.width: 1
            border.color: nameField.activeFocus ? identityRow.page.accentColor : identityRow.page.borderColor

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }
            Behavior on border.color {
                ColorAnimation { duration: Motion.durFast }
            }

            TextInput {
                id: nameField
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                font.family: identityRow.page.fontFamily
                font.pixelSize: 12
                color: identityRow.page.fgColor
                selectByMouse: true
                text: identityRow.page.appName
                onTextChanged: identityRow.page.appName = text
                Keys.onReturnPressed: identityRow.page.submit()

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: "e.g. figma"
                    font.family: identityRow.page.fontFamily
                    font.pixelSize: 12
                    color: Qt.rgba(identityRow.page.mutedColor.r, identityRow.page.mutedColor.g, identityRow.page.mutedColor.b, 0.4)
                    visible: !nameField.text && !nameField.activeFocus
                }
            }
        }
    }

    // Display Title Field
    Column {
        width: Math.round((parent.width - 12) * 0.52)
        spacing: 4

        Text {
            text: "Display Name (optional)"
            font.family: identityRow.page.fontFamily
            font.pixelSize: 11
            color: identityRow.page.mutedColor
        }

        Rectangle {
            width: parent.width
            height: 36
            radius: identityRow.page.inputRadius
            color: Qt.rgba(0, 0, 0, 0.25)
            border.width: 1
            border.color: titleField.activeFocus ? identityRow.page.accentColor : identityRow.page.borderColor

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }
            Behavior on border.color {
                ColorAnimation { duration: Motion.durFast }
            }

            TextInput {
                id: titleField
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                font.family: identityRow.page.fontFamily
                font.pixelSize: 12
                color: identityRow.page.fgColor
                selectByMouse: true
                text: identityRow.page.appTitle
                onTextChanged: identityRow.page.appTitle = text
                Keys.onReturnPressed: identityRow.page.submit()

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: "e.g. Figma Web"
                    font.family: identityRow.page.fontFamily
                    font.pixelSize: 12
                    color: Qt.rgba(identityRow.page.mutedColor.r, identityRow.page.mutedColor.g, identityRow.page.mutedColor.b, 0.4)
                    visible: !titleField.text && !titleField.activeFocus
                }
            }
        }
    }
}
