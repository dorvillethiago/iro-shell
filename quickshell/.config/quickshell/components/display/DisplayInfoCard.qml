pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

SettingsSection {
    id: section
    required property DisplayPage page
    theme: page.themeData
    title: "Details"
    readonly property var d: page.currentDisplay
    readonly property string size: {
        const w = d?.physical_width_mm, h = d?.physical_height_mm;
        return w && h ? w + " × " + h + " mm (" + Math.round(Math.hypot(w, h) / 25.4) + "\")" : "Unknown";
    }
    Grid {
        width: parent.width
        columns: 2
        rowSpacing: 10
        columnSpacing: 16
        Repeater {
            model: section.d ? [["Model", section.d.friendly_name], ["Connector", section.d.name], ["Resolution", section.d.width + " × " + section.d.height],
                                ["Refresh rate", section.d.refresh_rate + " Hz"], ["Physical size", section.size]] : []
            Column {
                required property var modelData
                width: (section.width - 16) / 2
                spacing: 2
                Label { theme: section.page.themeData; role: "caption"; text: parent.modelData[0] }
                Label { theme: section.page.themeData; face: parent.modelData[0] === "Model" ? "sans" : "mono"; text: parent.modelData[1]; width: parent.width }
            }
        }
    }
}
