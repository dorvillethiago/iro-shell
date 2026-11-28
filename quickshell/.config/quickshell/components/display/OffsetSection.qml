import QtQuick
import ".."

// X/Y layout offset of the selected monitor.
// State and actions stay in DisplayPage; this is its layout.
Rectangle {
    id: section

    required property DisplayPage page
    width: parent.width
    height: offsetCol.implicitHeight + 28
    radius: section.page.cardRadius
    color: section.page.cardColor
    border.width: 1
    border.color: section.page.borderColor

    Behavior on radius {
        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }

    Column {
        id: offsetCol
        anchors.fill: parent
        anchors.margins: 14
        spacing: 14

        // Section Title & Readout Row
        Item {
            width: parent.width
            height: Math.max(offsetTitleCol.implicitHeight, offsetReadoutBadge.height)

            Column {
                id: offsetTitleCol
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Text {
                    text: "Layout Offset (" + (section.page.currentDisplay ? section.page.currentDisplay.name : "") + ")"
                    font.pixelSize: 13
                    font.bold: true
                    color: section.page.fgColor
                }

                Text {
                    text: "Configure 2D screen coordinate placement relative to adjacent monitors"
                    font.pixelSize: 11
                    color: section.page.mutedColor
                }
            }

            // Large Offset Readout Badge
            Rectangle {
                id: offsetReadoutBadge
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                width: offsetReadoutText.implicitWidth + 18
                height: 28
                radius: section.page.badgeRadius
                color: Qt.rgba(section.page.accentColor.r, section.page.accentColor.g, section.page.accentColor.b, 0.15)
                border.width: 1
                border.color: Qt.rgba(section.page.accentColor.r, section.page.accentColor.g, section.page.accentColor.b, 0.4)

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Text {
                    id: offsetReadoutText
                    anchors.centerIn: parent
                    text: "X: " + section.page.activeX + "  •  Y: " + section.page.activeY
                    font.pixelSize: 12
                    font.bold: true
                    color: section.page.accentColor
                }
            }
        }

        // Row of Horizontal & Vertical Offset Control Boxes
        Row {
            width: parent.width
            spacing: 12

            // --- Horizontal (X) Offset Box ---
            Rectangle {
                width: (offsetCol.width - 12) / 2
                height: xCol.implicitHeight + 20
                radius: section.page.buttonRadius
                color: section.page.surfaceColor
                border.width: 1
                border.color: section.page.borderColor

                Column {
                    id: xCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Text {
                        text: "HORIZONTAL (X)"
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.8
                        color: section.page.mutedColor
                    }

                    // Stepper Row
                    Row {
                        width: parent.width
                        spacing: 4

                        // -50 Button
                        Rectangle {
                            width: 32; height: 32
                            radius: section.page.buttonRadius
                            color: xM50Mouse.containsMouse ? section.page.cardColor : "transparent"
                            border.width: 1
                            border.color: xM50Mouse.containsMouse ? section.page.accentColor : section.page.borderColor
                            Text { anchors.centerIn: parent; text: "-50"; font.pixelSize: 10; font.bold: true; color: section.page.fgColor }
                            MouseArea {
                                id: xM50Mouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftX(section.page.activeX - 50)
                            }
                        }

                        // -10 Button
                        Rectangle {
                            width: 30; height: 32
                            radius: section.page.buttonRadius
                            color: xM10Mouse.containsMouse ? section.page.cardColor : "transparent"
                            border.width: 1
                            border.color: xM10Mouse.containsMouse ? section.page.accentColor : section.page.borderColor
                            Text { anchors.centerIn: parent; text: "󰍴"; font.family: section.page.fontFamily; font.pixelSize: 13; color: section.page.fgColor }
                            MouseArea {
                                id: xM10Mouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftX(section.page.activeX - 10)
                            }
                        }

                        // Editable Input
                        Rectangle {
                            width: parent.width - (32 * 2 + 30 * 2 + 16)
                            height: 32
                            radius: section.page.buttonRadius
                            color: section.page.cardColor
                            border.width: 1
                            border.color: xInput.activeFocus ? section.page.accentColor : section.page.borderColor

                            TextInput {
                                id: xInput
                                anchors.fill: parent
                                anchors.margins: 4
                                verticalAlignment: TextInput.AlignVCenter
                                horizontalAlignment: TextInput.AlignHCenter
                                text: String(section.page.activeX)
                                font.pixelSize: 12
                                font.bold: true
                                color: section.page.fgColor
                                selectByMouse: true
                                onEditingFinished: {
                                    let parsed = parseInt(text.trim(), 10);
                                    if (!isNaN(parsed)) section.page.setDraftX(parsed);
                                    else text = String(section.page.activeX);
                                }
                            }

                            Connections {
                                target: section.page
                                function onActiveXChanged() {
                                    if (!xInput.activeFocus) {
                                        xInput.text = String(section.page.activeX);
                                    }
                                }
                            }
                        }

                        // +10 Button
                        Rectangle {
                            width: 30; height: 32
                            radius: section.page.buttonRadius
                            color: xP10Mouse.containsMouse ? section.page.cardColor : "transparent"
                            border.width: 1
                            border.color: xP10Mouse.containsMouse ? section.page.accentColor : section.page.borderColor
                            Text { anchors.centerIn: parent; text: "󰐕"; font.family: section.page.fontFamily; font.pixelSize: 13; color: section.page.fgColor }
                            MouseArea {
                                id: xP10Mouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftX(section.page.activeX + 10)
                            }
                        }

                        // +50 Button
                        Rectangle {
                            width: 32; height: 32
                            radius: section.page.buttonRadius
                            color: xP50Mouse.containsMouse ? section.page.cardColor : "transparent"
                            border.width: 1
                            border.color: xP50Mouse.containsMouse ? section.page.accentColor : section.page.borderColor
                            Text { anchors.centerIn: parent; text: "+50"; font.pixelSize: 10; font.bold: true; color: section.page.fgColor }
                            MouseArea {
                                id: xP50Mouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftX(section.page.activeX + 50)
                            }
                        }
                    }

                    // Quick Alignment Presets
                    Row {
                        width: parent.width
                        spacing: 6

                        Rectangle {
                            width: (parent.width - 6) / 2
                            height: 26
                            radius: section.page.badgeRadius
                            color: section.page.activeX === 0 ? section.page.accentColor : (xZeroMouse.containsMouse ? section.page.cardColor : "transparent")
                            border.width: 1
                            border.color: section.page.activeX === 0 ? section.page.accentColor : section.page.borderColor
                            Text {
                                anchors.centerIn: parent
                                text: "Origin (x=0)"
                                font.pixelSize: 10
                                font.bold: true
                                color: section.page.activeX === 0 ? Defaults.accentText : section.page.fgColor
                            }
                            MouseArea {
                                id: xZeroMouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftX(0)
                            }
                        }

                        Rectangle {
                            id: xCenterBtn
                            readonly property int centerOffset: {
                                if (!section.page.displays || section.page.displays.length < 2) return 0;
                                let other = section.page.displays.find(d => d.name !== (section.page.currentDisplay ? section.page.currentDisplay.name : ""));
                                if (!other) return 0;
                                let otherScale = section.page.draftScales[other.name] ?? other.scale ?? 1.0;
                                let myScale = section.page.activeScale || 1.0;
                                let otherW = Math.round(other.width / otherScale);
                                let myW = Math.round((section.page.currentDisplay ? section.page.currentDisplay.width ?? 0 : 0) / myScale);
                                return Math.max(0, Math.round((otherW - myW) / 2));
                            }
                            width: (parent.width - 6) / 2
                            height: 26
                            radius: section.page.badgeRadius
                            color: section.page.activeX === centerOffset && centerOffset > 0 ? section.page.accentColor : (xCenterMouse.containsMouse ? section.page.cardColor : "transparent")
                            border.width: 1
                            border.color: section.page.activeX === centerOffset && centerOffset > 0 ? section.page.accentColor : section.page.borderColor
                            Text {
                                anchors.centerIn: parent
                                text: "Center (" + xCenterBtn.centerOffset + "px)"
                                font.pixelSize: 10
                                font.bold: true
                                color: section.page.activeX === xCenterBtn.centerOffset && xCenterBtn.centerOffset > 0 ? Defaults.accentText : section.page.fgColor
                            }
                            MouseArea {
                                id: xCenterMouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftX(xCenterBtn.centerOffset)
                            }
                        }
                    }
                }
            }

            // --- Vertical (Y) Offset Box ---
            Rectangle {
                width: (offsetCol.width - 12) / 2
                height: yCol.implicitHeight + 20
                radius: section.page.buttonRadius
                color: section.page.surfaceColor
                border.width: 1
                border.color: section.page.borderColor

                Column {
                    id: yCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Text {
                        text: "VERTICAL (Y)"
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.8
                        color: section.page.mutedColor
                    }

                    // Stepper Row
                    Row {
                        width: parent.width
                        spacing: 4

                        // -50 Button
                        Rectangle {
                            width: 32; height: 32
                            radius: section.page.buttonRadius
                            color: yM50Mouse.containsMouse ? section.page.cardColor : "transparent"
                            border.width: 1
                            border.color: yM50Mouse.containsMouse ? section.page.accentColor : section.page.borderColor
                            Text { anchors.centerIn: parent; text: "-50"; font.pixelSize: 10; font.bold: true; color: section.page.fgColor }
                            MouseArea {
                                id: yM50Mouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftY(section.page.activeY - 50)
                            }
                        }

                        // -10 Button
                        Rectangle {
                            width: 30; height: 32
                            radius: section.page.buttonRadius
                            color: yM10Mouse.containsMouse ? section.page.cardColor : "transparent"
                            border.width: 1
                            border.color: yM10Mouse.containsMouse ? section.page.accentColor : section.page.borderColor
                            Text { anchors.centerIn: parent; text: "󰍴"; font.family: section.page.fontFamily; font.pixelSize: 13; color: section.page.fgColor }
                            MouseArea {
                                id: yM10Mouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftY(section.page.activeY - 10)
                            }
                        }

                        // Editable Input
                        Rectangle {
                            width: parent.width - (32 * 2 + 30 * 2 + 16)
                            height: 32
                            radius: section.page.buttonRadius
                            color: section.page.cardColor
                            border.width: 1
                            border.color: yInput.activeFocus ? section.page.accentColor : section.page.borderColor

                            TextInput {
                                id: yInput
                                anchors.fill: parent
                                anchors.margins: 4
                                verticalAlignment: TextInput.AlignVCenter
                                horizontalAlignment: TextInput.AlignHCenter
                                text: String(section.page.activeY)
                                font.pixelSize: 12
                                font.bold: true
                                color: section.page.fgColor
                                selectByMouse: true
                                onEditingFinished: {
                                    let parsed = parseInt(text.trim(), 10);
                                    if (!isNaN(parsed)) section.page.setDraftY(parsed);
                                    else text = String(section.page.activeY);
                                }
                            }

                            Connections {
                                target: section.page
                                function onActiveYChanged() {
                                    if (!yInput.activeFocus) {
                                        yInput.text = String(section.page.activeY);
                                    }
                                }
                            }
                        }

                        // +10 Button
                        Rectangle {
                            width: 30; height: 32
                            radius: section.page.buttonRadius
                            color: yP10Mouse.containsMouse ? section.page.cardColor : "transparent"
                            border.width: 1
                            border.color: yP10Mouse.containsMouse ? section.page.accentColor : section.page.borderColor
                            Text { anchors.centerIn: parent; text: "󰐕"; font.family: section.page.fontFamily; font.pixelSize: 13; color: section.page.fgColor }
                            MouseArea {
                                id: yP10Mouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftY(section.page.activeY + 10)
                            }
                        }

                        // +50 Button
                        Rectangle {
                            width: 32; height: 32
                            radius: section.page.buttonRadius
                            color: yP50Mouse.containsMouse ? section.page.cardColor : "transparent"
                            border.width: 1
                            border.color: yP50Mouse.containsMouse ? section.page.accentColor : section.page.borderColor
                            Text { anchors.centerIn: parent; text: "+50"; font.pixelSize: 10; font.bold: true; color: section.page.fgColor }
                            MouseArea {
                                id: yP50Mouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftY(section.page.activeY + 50)
                            }
                        }
                    }

                    // Quick Alignment Presets
                    Row {
                        width: parent.width
                        spacing: 6

                        Rectangle {
                            width: (parent.width - 6) / 2
                            height: 26
                            radius: section.page.badgeRadius
                            color: section.page.activeY === 0 ? section.page.accentColor : (yZeroMouse.containsMouse ? section.page.cardColor : "transparent")
                            border.width: 1
                            border.color: section.page.activeY === 0 ? section.page.accentColor : section.page.borderColor
                            Text {
                                anchors.centerIn: parent
                                text: "Origin (y=0)"
                                font.pixelSize: 10
                                font.bold: true
                                color: section.page.activeY === 0 ? Defaults.accentText : section.page.fgColor
                            }
                            MouseArea {
                                id: yZeroMouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftY(0)
                            }
                        }

                        Rectangle {
                            id: yStackBtn
                            readonly property int stackOffset: {
                                if (!section.page.displays || section.page.displays.length < 2) return 0;
                                let other = section.page.displays.find(d => d.name !== (section.page.currentDisplay ? section.page.currentDisplay.name : ""));
                                if (!other) return 0;
                                let otherScale = section.page.draftScales[other.name] ?? other.scale ?? 1.0;
                                return Math.round(other.height / otherScale);
                            }
                            width: (parent.width - 6) / 2
                            height: 26
                            radius: section.page.badgeRadius
                            color: section.page.activeY === stackOffset && stackOffset > 0 ? section.page.accentColor : (yStackMouse.containsMouse ? section.page.cardColor : "transparent")
                            border.width: 1
                            border.color: section.page.activeY === stackOffset && stackOffset > 0 ? section.page.accentColor : section.page.borderColor
                            Text {
                                anchors.centerIn: parent
                                text: "Stack Below (" + yStackBtn.stackOffset + ")"
                                font.pixelSize: 10
                                font.bold: true
                                color: section.page.activeY === yStackBtn.stackOffset && yStackBtn.stackOffset > 0 ? Defaults.accentText : section.page.fgColor
                            }
                            MouseArea {
                                id: yStackMouse
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: section.page.setDraftY(yStackBtn.stackOffset)
                            }
                        }
                    }
                }
            }
        }
    }
}
