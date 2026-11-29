pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

SettingsSection {
    id: section
    required property DisplayPage page
    theme: page.themeData
    title: "Scale"
    description: {
        const d = page.currentDisplay;
        if (!d) return "";
        const s = page.activeScale || 1.0;
        return "Looks like " + Math.round(d.width / s) + " × " + Math.round(d.height / s);
    }
    value: Math.round(page.activeScale * 100) + "%"

    Row {
        width: parent.width
        spacing: 8
        Repeater {
            model: [1.0, 1.25, 1.5, 1.75, 2.0]
            OptionButton {
                required property real modelData
                theme: section.page.themeData
                width: (section.width - 32) / 5
                text: Math.round(modelData * 100) + "%"
                face: "mono"
                selected: Math.abs(section.page.activeScale - modelData) < 0.02
                onClicked: section.page.setDraftScale(modelData)
            }
        }
    }
    Row {
        width: parent.width
        spacing: 10
        SettingsButton { theme: section.page.themeData; icon: "󰍴"; onClicked: section.page.setDraftScale(Math.max(1.0, section.page.activeScale - 0.05)) }
        // Slider Track
        Rectangle {
            id: sliderTrack
            width: parent.width - 76
            height: 28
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
                anchors.margins: 1
                radius: Math.max(0, sliderTrack.radius - 1)
                // Scale ranges from 1.0 (0%) to 2.25 (100%)
                readonly property real ratio: Math.max(0.0, Math.min(1.0, (section.page.activeScale - 1.0) / 1.25))
                // reaches the middle of the handle; never narrower than its own rounding
                width: Math.max(radius * 2, handle.x + handle.width / 2)
                color: Qt.rgba(section.page.accentColor.r, section.page.accentColor.g, section.page.accentColor.b, 0.22)

                Behavior on width {
                    enabled: !section.page.isDraggingSlider
                    NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
                }
            }

            // Draggable Thumb Handle
            Rectangle {
                id: handle
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(2, Math.min(sliderTrack.width - width - 2, (sliderTrack.width - width) * fillBar.ratio))
                width: 10
                height: 18
                radius: section.page.themeRadius === 0 ? 0 : 3
                color: section.page.accentColor

                Behavior on radius {
                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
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

        SettingsButton { theme: section.page.themeData; icon: "󰐕"; onClicked: section.page.setDraftScale(Math.min(2.25, section.page.activeScale + 0.05)) }
    }
}
