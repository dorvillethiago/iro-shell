import QtQuick
import ".."
import "../settings"

SettingsSection {
    id: section
    required property DisplayPage page
    theme: page.themeData
    title: "Position"
    description: "Where this monitor sits in the desktop layout"
    value: page.activeX + ", " + page.activeY

    readonly property var other: page.displays.find(d => d.name !== page.currentDisplay?.name) ?? null
    function logical(d, key, scale) { return d ? Math.round((page.modeOf(d) ?? d)[key] / scale) : 0; }
    readonly property real otherScale: other ? (page.draftScales[other.name] ?? other.scale ?? 1) : 1
    readonly property int centerX: other ? Math.max(0, Math.round((logical(other, "width", otherScale) - logical(page.currentDisplay, "width", page.activeScale || 1)) / 2)) : 0
    readonly property int belowY: other ? logical(other, "height", otherScale) : 0

    Row {
        width: parent.width
        spacing: 16
        AxisControl { theme: section.page.themeData; width: (section.width - 16) / 2; label: "Horizontal"; value: section.page.activeX; suggestionText: "Center"; suggestion: section.centerX; onMoved: v => section.page.setDraftX(v) }
        AxisControl { theme: section.page.themeData; width: (section.width - 16) / 2; label: "Vertical"; value: section.page.activeY; suggestionText: "Below"; suggestion: section.belowY; onMoved: v => section.page.setDraftY(v) }
    }
}
