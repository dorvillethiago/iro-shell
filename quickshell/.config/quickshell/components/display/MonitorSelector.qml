pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Connected monitor cards and the Detect button.
// State and actions stay in DisplayPage; this is its layout.
Column {
    id: section

    required property DisplayPage page
    width: parent.width
    spacing: 8

    Item {
        width: parent.width
        height: 26

        // Left: Section Category & Count
        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Text {
                text: "CONNECTED MONITORS"
                font.family: section.page.fontFamily
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.8
                color: section.page.mutedColor
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }

            Text {
                text: "•  " + section.page.displays.length + (section.page.displays.length === 1 ? " display" : " displays")
                font.family: section.page.fontFamily
                font.pixelSize: 10
                font.bold: true
                color: section.page.accentColor
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
            }
        }

        // Right: In-Content Action (Detect / Refresh Displays Button)
        Rectangle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: dispDetectRow.implicitWidth + 14
            height: 26
            radius: section.page.buttonRadius
            color: dispDetectMouse.containsMouse ? section.page.surfaceColor : "transparent"
            border.width: 1
            border.color: dispDetectMouse.containsMouse ? (section.page.themeData.foreground_muted ?? Defaults.foregroundMuted) : section.page.borderColor

            Behavior on radius {
                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
            }
            Behavior on color {
                ColorAnimation { duration: Motion.durFast }
            }

            Row {
                id: dispDetectRow
                anchors.centerIn: parent
                spacing: 5

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰑐"
                    font.family: section.page.fontFamily
                    font.pixelSize: 12
                    color: section.page.isRefreshing ? section.page.accentColor : section.page.fgColor
                    rotation: section.page.isRefreshing ? 360 : 0
                    Behavior on rotation {
                        NumberAnimation { duration: Motion.durSlow; easing.type: Motion.easeStandard }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Detect"
                    font.family: section.page.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: section.page.fgColor
                }
            }

            MouseArea {
                id: dispDetectMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: section.page.refresh()
            }
        }
    }

    // Monitors Cards Row
    Flow {
        width: parent.width
        spacing: 10

        Repeater {
            model: section.page.displays

            Rectangle {
                id: monCard
                required property var modelData
                required property int index

                readonly property bool isSelected: section.page.selectedIndex === index
                readonly property bool isFocused: modelData.is_focused ?? false

                width: Math.max(220, (section.width - 10) / Math.max(1, Math.min(2, section.page.displays.length)))
                height: 84
                radius: section.page.cardRadius
                color: isSelected
                       ? Qt.rgba(section.page.accentColor.r, section.page.accentColor.g, section.page.accentColor.b, 0.1)
                       : (cardMouse.containsMouse ? section.page.surfaceColor : section.page.cardColor)
                border.width: isSelected ? 1.5 : 1
                border.color: isSelected ? section.page.accentColor : (cardMouse.containsMouse ? Qt.rgba(section.page.accentColor.r, section.page.accentColor.g, section.page.accentColor.b, 0.4) : section.page.borderColor)

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }
                Behavior on border.color {
                    ColorAnimation { duration: Motion.durFast }
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 12

                    // Top row: icon + name + badges
                    Row {
                        width: parent.width
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰍹"
                            font.family: section.page.fontFamily
                            font.pixelSize: 16
                            color: isSelected ? section.page.accentColor : section.page.fgColor
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: monCard.modelData.friendly_name || monCard.modelData.name
                            font.pixelSize: 13
                            font.bold: isSelected
                            color: isSelected ? section.page.accentColor : section.page.fgColor
                            elide: Text.ElideRight
                            width: monCard.width - 56 - (monCard.isFocused ? 16 : 0)
                        }

                        // Active Dot Badge
                        Rectangle {
                            visible: monCard.isFocused
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: section.page.successColor
                        }
                    }

                    // Bottom row: resolution, refresh rate, and scale badge
                    Item {
                        width: parent.width
                        height: 18

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: monCard.modelData.width + " × " + monCard.modelData.height + " @ " + monCard.modelData.refresh_rate + "Hz"
                            font.pixelSize: 11
                            color: section.page.mutedColor
                        }

                        // Current Scale Badge
                        Rectangle {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: scalePillText.implicitWidth + 8
                            height: 18
                            radius: section.page.badgeRadius
                            readonly property real cardScale: section.page.draftScales[monCard.modelData.name] ?? monCard.modelData.scale ?? 1.0
                            readonly property bool isModified: Math.abs(cardScale - monCard.modelData.scale) > 0.01

                            color: isSelected ? section.page.accentColor : section.page.surfaceColor
                            border.width: 1
                            border.color: isSelected ? section.page.accentColor : (isModified ? section.page.accentColor : section.page.borderColor)

                            Behavior on radius {
                                NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                            }

                            Text {
                                id: scalePillText
                                anchors.centerIn: parent
                                text: Math.round(parent.cardScale * 100) + "%"
                                font.pixelSize: 10
                                font.bold: true
                                color: isSelected ? Defaults.accentText : (parent.isModified ? section.page.accentColor : section.page.fgColor)
                            }
                        }
                    }
                }

                MouseArea {
                    id: cardMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        section.page.selectedIndex = monCard.index;
                    }
                }
            }
        }
    }
}
