pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Scale readout, presets and slider for the selected monitor.
// State and actions stay in DisplayPage; this is its layout.
Rectangle {
    id: section

    required property DisplayPage page
    width: parent.width
    height: scaleCol.implicitHeight + 28
    radius: section.page.cardRadius
    color: section.page.cardColor
    border.width: 1
    border.color: section.page.borderColor

    Behavior on radius {
        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
    }

    Column {
        id: scaleCol
        anchors.fill: parent
        anchors.margins: 14
        spacing: 14

        // Section Title & Readout Row
        Item {
            width: parent.width
            height: Math.max(scaleTitleCol.implicitHeight, scaleReadoutBadge.height)

            Column {
                id: scaleTitleCol
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Text {
                    text: "Display Scale (" + (section.page.currentDisplay ? section.page.currentDisplay.name : "") + ")"
                    font.pixelSize: 13
                    font.bold: true
                    color: section.page.fgColor
                }

                Text {
                    text: "Scale windows and content for comfortable viewing on high-resolution screens"
                    font.pixelSize: 11
                    color: section.page.mutedColor
                }
            }

            // Large Scale Readout Badge
            Rectangle {
                id: scaleReadoutBadge
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                width: scaleReadoutText.implicitWidth + 18
                height: 28
                radius: section.page.badgeRadius
                color: Qt.rgba(section.page.accentColor.r, section.page.accentColor.g, section.page.accentColor.b, 0.15)
                border.width: 1
                border.color: Qt.rgba(section.page.accentColor.r, section.page.accentColor.g, section.page.accentColor.b, 0.4)

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                }

                Text {
                    id: scaleReadoutText
                    anchors.centerIn: parent
                    text: Math.round(section.page.activeScale * 100) + "% (" + section.page.activeScale.toFixed(2) + "x)"
                    font.pixelSize: 12
                    font.bold: true
                    color: section.page.accentColor
                }
            }
        }

        // Quick Scale Presets (100%, 125%, 150%, 175%, 200%)
        Column {
            width: parent.width
            spacing: 8

            Text {
                text: "PRESETS"
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.8
                color: section.page.mutedColor
            }

            Row {
                spacing: 8
                width: parent.width

                Repeater {
                    model: [1.0, 1.25, 1.5, 1.75, 2.0]

                    Rectangle {
                        id: presetBtn
                        required property real modelData

                        readonly property bool isCurrent: Math.abs(section.page.activeScale - modelData) < 0.02
                        width: Math.max(68, (scaleCol.width - 32) / 5)
                        height: 42
                        radius: section.page.buttonRadius
                        color: isCurrent
                               ? section.page.accentColor
                               : (presetMouse.containsMouse ? section.page.surfaceColor : "transparent")
                        border.width: 1
                        border.color: isCurrent ? section.page.accentColor : (presetMouse.containsMouse ? section.page.accentColor : section.page.borderColor)

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                        Behavior on border.color {
                            ColorAnimation { duration: Motion.durFast }
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 2

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Math.round(presetBtn.modelData * 100) + "%"
                                font.pixelSize: 11
                                font.bold: true
                                color: presetBtn.isCurrent ? Defaults.accentText : section.page.fgColor
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: presetBtn.modelData.toFixed(2) + "x"
                                font.pixelSize: 9
                                color: presetBtn.isCurrent ? Defaults.accentTextMuted : section.page.mutedColor
                            }
                        }

                        MouseArea {
                            id: presetMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: section.page.setDraftScale(presetBtn.modelData)
                        }
                    }
                }
            }
        }

        // Fine Slider Adjustment
        Column {
            width: parent.width
            spacing: 8

            Text {
                text: "CUSTOM SCALE SLIDER"
                font.pixelSize: 10
                font.bold: true
                font.letterSpacing: 0.6
                color: section.page.mutedColor
            }

            Row {
                width: parent.width
                spacing: 10

                // Stepper Minus Button (-5%)
                Rectangle {
                    id: minusBtn
                    width: 32
                    height: 32
                    radius: section.page.buttonRadius
                    color: minusMouse.containsMouse ? section.page.surfaceColor : "transparent"
                    border.width: 1
                    border.color: minusMouse.containsMouse ? section.page.accentColor : section.page.borderColor
                    anchors.verticalCenter: parent.verticalCenter

                    Behavior on radius {
                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Motion.durFast }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "󰍴"
                        font.family: section.page.fontFamily
                        font.pixelSize: 14
                        color: section.page.activeScale > 1.0 ? section.page.fgColor : section.page.mutedColor
                    }

                    MouseArea {
                        id: minusMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            let next = Math.max(1.0, section.page.activeScale - 0.05);
                            section.page.setDraftScale(next);
                        }
                    }
                }

                // Slider Track
                Rectangle {
                    id: sliderTrack
                    width: parent.width - 84
                    height: 32
                    radius: section.page.buttonRadius
                    color: section.page.surfaceColor
                    border.width: 1
                    border.color: sliderMouse.containsMouse ? section.page.accentColor : section.page.borderColor
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true

                    Behavior on radius {
                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Motion.durFast }
                    }

                    // Fill Progress
                    Rectangle {
                        id: fillBar
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        // Scale ranges from 1.0 (0%) to 2.25 (100%)
                        readonly property real ratio: Math.max(0.0, Math.min(1.0, (section.page.activeScale - 1.0) / 1.25))
                        width: Math.max(0, parent.width * ratio)
                        color: Qt.rgba(section.page.accentColor.r, section.page.accentColor.g, section.page.accentColor.b, 0.22)

                        Behavior on width {
                            enabled: !section.page.isDraggingSlider
                            NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
                        }
                    }

                    // Draggable Thumb Handle
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(2, Math.min(sliderTrack.width - width - 2, (sliderTrack.width - width) * fillBar.ratio))
                        width: 10
                        height: 22
                        radius: section.page.themeRadius === 0 ? 0 : 3
                        color: section.page.accentColor

                        Behavior on radius {
                            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                        }
                    }

                    // Min / Max Range Text
                    Item {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "100%"
                            font.pixelSize: 10
                            font.bold: true
                            color: section.page.mutedColor
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: "225%"
                            font.pixelSize: 10
                            font.bold: true
                            color: section.page.mutedColor
                        }
                    }

                    MouseArea {
                        id: sliderMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        function updateFromMouse(mouseX) {
                            let ratio = Math.max(0.0, Math.min(1.0, mouseX / sliderTrack.width));
                            let newScale = 1.0 + (ratio * 1.25);
                            // Round to 0.05 step
                            newScale = Math.round(newScale / 0.05) * 0.05;
                            section.page.setDraftScale(newScale);
                        }

                        onPressed: mouse => {
                            section.page.isDraggingSlider = true;
                            updateFromMouse(mouse.x);
                        }

                        onPositionChanged: mouse => {
                            if (section.page.isDraggingSlider) {
                                updateFromMouse(mouse.x);
                            }
                        }

                        onReleased: {
                            section.page.isDraggingSlider = false;
                        }
                    }
                }

                // Stepper Plus Button (+5%)
                Rectangle {
                    id: plusBtn
                    width: 32
                    height: 32
                    radius: section.page.buttonRadius
                    color: plusMouse.containsMouse ? section.page.surfaceColor : "transparent"
                    border.width: 1
                    border.color: plusMouse.containsMouse ? section.page.accentColor : section.page.borderColor
                    anchors.verticalCenter: parent.verticalCenter

                    Behavior on radius {
                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Motion.durFast }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "󰐕"
                        font.family: section.page.fontFamily
                        font.pixelSize: 14
                        color: section.page.activeScale < 2.25 ? section.page.fgColor : section.page.mutedColor
                    }

                    MouseArea {
                        id: plusMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            let next = Math.min(2.25, section.page.activeScale + 0.05);
                            section.page.setDraftScale(next);
                        }
                    }
                }
            }
        }

        // Logical Resolution Note
        Text {
            text: {
                if (!section.page.currentDisplay) return "";
                let w = section.page.currentDisplay.width ?? 0;
                let h = section.page.currentDisplay.height ?? 0;
                let s = section.page.activeScale || 1.0;
                let lw = Math.round(w / s);
                let lh = Math.round(h / s);
                return "Virtual Desktop: " + lw + " × " + lh + " logical pixels (native " + w + " × " + h + ")";
            }
            font.pixelSize: 11
            color: section.page.mutedColor
        }
    }
}
