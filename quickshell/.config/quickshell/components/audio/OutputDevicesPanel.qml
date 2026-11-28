pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Output devices, with the current one marked; click to switch.
// State and actions stay in AudioPopover; this is its layout.
Rectangle {
    id: outPanel

    required property AudioPopover page
    height: outCol.implicitHeight + (outPanel.page.internalPadding * 2)
    radius: outPanel.page.cornerRadius
    color: {
        let base = Qt.color(outPanel.page.bgColor);
        return Qt.rgba(base.r, base.g, base.b, outPanel.page.bgOpacity);
    }
    border.color: outPanel.page.borderColor
    border.width: 1
    clip: true

    Column {
        id: outCol
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: outPanel.page.internalPadding
        }
        spacing: 8

        // 2.1 Section Label & Count
        Item {
            width: parent.width
            height: 16

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "󰓃"
                    font.family: outPanel.page.fontFamily
                    font.pixelSize: 12
                    color: outPanel.page.accentColor
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "OUTPUT DEVICES"
                    font.family: outPanel.page.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: outPanel.page.mutedColor
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: outPanel.page.availableSinks.length.toString()
                font.family: outPanel.page.fontFamily
                font.pixelSize: 10
                font.bold: true
                color: outPanel.page.mutedColor
            }
        }

        // 2.2 Device Items
        Repeater {
            model: outPanel.page.availableSinks

            Rectangle {
                id: sinkItem
                required property var modelData
                width: parent.width
                height: 34
                radius: outPanel.page.cornerRadius === 0 ? 0 : Math.min(8, Math.round(outPanel.page.cornerRadius * 0.5))

                readonly property bool isSelected: (outPanel.page.sink && outPanel.page.sink.id === modelData.id)

                color: isSelected ?
                       Qt.rgba(outPanel.page.accentColor.r, outPanel.page.accentColor.g, outPanel.page.accentColor.b, 0.12) :
                       (sinkItemMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.05) : "transparent")
                border.color: isSelected ? outPanel.page.accentColor : "transparent"
                border.width: 1

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }
                Behavior on color {
                    ColorAnimation { duration: Motion.durFast }
                }
                Behavior on border.color {
                    ColorAnimation { duration: Motion.durFast }
                }

                Item {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10

                    Row {
                        anchors.left: parent.left
                        anchors.right: checkmarkText.visible ? checkmarkText.left : parent.right
                        anchors.rightMargin: checkmarkText.visible ? 8 : 0
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: outPanel.page.getDeviceIcon(sinkItem.modelData.description || sinkItem.modelData.name, true)
                            font.family: outPanel.page.fontFamily
                            font.pixelSize: 14
                            color: sinkItem.isSelected ? outPanel.page.accentColor : outPanel.page.mutedColor
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 24
                            text: sinkItem.modelData.description || sinkItem.modelData.name || "Output Device"
                            textFormat: Text.PlainText
                            font.family: outPanel.page.fontFamily
                            font.pixelSize: 11
                            font.bold: sinkItem.isSelected
                            color: sinkItem.isSelected ? outPanel.page.fgColor : outPanel.page.mutedColor
                            elide: Text.ElideRight

                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                        }
                    }

                    Text {
                        id: checkmarkText
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰄬"
                        font.family: outPanel.page.fontFamily
                        font.pixelSize: 13
                        font.bold: true
                        color: outPanel.page.accentColor
                        visible: sinkItem.isSelected
                    }
                }

                MouseArea {
                    id: sinkItemMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: outPanel.page.setDefaultSink(sinkItem.modelData)
                }
            }
        }
    }
}
