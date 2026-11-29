import QtQuick
import ".."

Item {
    id: headerRoot

    property alias text: input.text
    property string placeholderText: "Search applications..."
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color borderColor: Defaults.border
    property int internalPadding: 12

    signal navigateDown()
    signal navigateUp()
    signal accept()
    signal cancel()
    signal clear()

    implicitHeight: Math.max(48, 32 + internalPadding * 2)
    height: implicitHeight

    function focusInput(): void {
        input.forceActiveFocus();
        input.selectAll();
    }

    function clearInput(): void {
        input.text = "";
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: internalPadding + 6
        anchors.rightMargin: internalPadding + 4
        spacing: 14

        // Search magnifying glass icon
        Text {
            id: searchIcon
            anchors.verticalCenter: parent.verticalCenter
            text: "󰍉"
            font.family: Type.glyphs
            font.pixelSize: 20
            color: input.activeFocus ? headerRoot.accentColor : headerRoot.mutedColor

            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }
        }

        // Search text input
        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - searchIcon.width - rightActions.width - (parent.spacing * 2)
            height: parent.height

            TextInput {
                id: input
                anchors.fill: parent
                verticalAlignment: TextInput.AlignVCenter
                font.family: Type.sans
                font.pixelSize: 15
                color: headerRoot.fgColor
                selectedTextColor: headerRoot.fgColor
                selectionColor: Qt.rgba(headerRoot.accentColor.r, headerRoot.accentColor.g, headerRoot.accentColor.b, 0.35)
                selectByMouse: true
                activeFocusOnPress: true
                clip: true

                Text {
                    anchors.fill: parent
                    leftPadding: 3   // or the cursor stands on the first letter
                    verticalAlignment: Text.AlignVCenter
                    text: headerRoot.placeholderText
                    font: input.font
                    color: headerRoot.mutedColor
                    visible: !input.text && !input.inputMethodComposing
                    opacity: 0.7
                }

                Keys.onDownPressed: (event) => {
                    event.accepted = true;
                    headerRoot.navigateDown();
                }
                Keys.onUpPressed: (event) => {
                    event.accepted = true;
                    headerRoot.navigateUp();
                }
                Keys.onTabPressed: (event) => {
                    event.accepted = true;
                    headerRoot.navigateDown();
                }
                Keys.onBacktabPressed: (event) => {
                    event.accepted = true;
                    headerRoot.navigateUp();
                }
                Keys.onReturnPressed: (event) => {
                    event.accepted = true;
                    headerRoot.accept();
                }
                Keys.onEnterPressed: (event) => {
                    event.accepted = true;
                    headerRoot.accept();
                }
                Keys.onEscapePressed: (event) => {
                    event.accepted = true;
                    headerRoot.cancel();
                }
            }
        }

        // Right side badges: Clear button (if text) & ESC badge
        Row {
            id: rightActions
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // Clear button (visible when query present)
            Rectangle {
                id: clearBtn
                width: 22
                height: 22
                radius: 11
                anchors.verticalCenter: parent.verticalCenter
                color: clearMouse.containsMouse ? Qt.rgba(headerRoot.fgColor.r, headerRoot.fgColor.g, headerRoot.fgColor.b, 0.15) : "transparent"
                visible: input.text.length > 0

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }

                Text {
                    anchors.centerIn: parent
                    text: "󰅖"
                    font.family: Type.glyphs
                    font.pixelSize: 13
                    color: clearMouse.containsMouse ? headerRoot.fgColor : headerRoot.mutedColor
                }

                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        input.text = "";
                        input.forceActiveFocus();
                        headerRoot.clear();
                    }
                }
            }

            // ESC Badge
            Rectangle {
                width: escText.implicitWidth + 10
                height: 20
                radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(headerRoot.borderColor.r, headerRoot.borderColor.g, headerRoot.borderColor.b, 0.25)
                border.width: 1
                border.color: Qt.rgba(headerRoot.borderColor.r, headerRoot.borderColor.g, headerRoot.borderColor.b, 0.6)

                Text {
                    id: escText
                    anchors.centerIn: parent
                    text: "ESC"
                    font.family: Type.mono
                    font.pixelSize: Type.badge
                    font.weight: Font.DemiBold
                    color: headerRoot.mutedColor
                }
            }
        }
    }
}
