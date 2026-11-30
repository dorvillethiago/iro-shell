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
        const m = page.activeMode;
        const s = page.activeScale || 1.0;
        return "Looks like " + Math.round((m?.width ?? d.width) / s) + " × " + Math.round((m?.height ?? d.height) / s);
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
        Slider {
            theme: section.page.themeData
            width: parent.width - 76
            from: 1
            to: 2.25
            step: 0.05
            value: section.page.activeScale
            onMoved: value => section.page.setDraftScale(value)
        }

        SettingsButton { theme: section.page.themeData; icon: "󰐕"; onClicked: section.page.setDraftScale(Math.min(2.25, section.page.activeScale + 0.05)) }
    }
}
