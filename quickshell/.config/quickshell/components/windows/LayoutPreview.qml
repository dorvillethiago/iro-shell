pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "../settings"

// A small screen with three windows, laid out the way niri would with these settings.
// The middle window is the focused one, reached from the one on its left.
Rectangle {
    id: preview
    required property var theme
    property real gaps: Defaults.windowGaps
    property string columnWidth: "wide"
    property string center: "on-overflow"

    readonly property real shrink: screen.width / 1920   // of a 1920 wide screen
    readonly property real gap: gaps * shrink
    readonly property real proportion: ({ third: 1 / 3, half: 0.5, "two-thirds": 2 / 3, wide: 0.8665, full: 1 })[columnWidth] ?? 0.8665
    // As in niri: a proportion of the width, with the gaps taken out of it.
    readonly property real column: (screen.width - gap) * proportion - gap
    readonly property bool bothFit: 2 * (column + gap) + gap <= screen.width + 0.5
    readonly property real view: {
        const left = column + gap;   // of the focused window, from the first one's
        if (center === "always" || (center === "on-overflow" && !bothFit)) return left - (screen.width - column) / 2;
        return bothFit ? -gap : left + column + gap - screen.width;
    }
    readonly property int cornerRadius: (theme.border_radius ?? 16) === 0 ? 0 : 5

    width: parent?.width ?? 0
    height: 150
    radius: (theme.border_radius ?? 16) === 0 ? 0 : Math.min(10, Math.round((theme.border_radius ?? 16) * 0.5))
    color: theme.background ?? Defaults.background
    border.width: 1
    border.color: theme.border ?? Defaults.border

    Item {
        id: screen
        anchors.centerIn: parent
        height: 126
        width: 300
        clip: true

        Rectangle {
            anchors.fill: parent
            radius: preview.cornerRadius
            color: preview.theme.surface_variant ?? Defaults.surfaceVariant
        }
        Repeater {
            model: 3
            Rectangle {
                required property int index
                readonly property bool focused: index === 1
                x: index * (preview.column + preview.gap) - preview.view
                y: preview.gap
                width: preview.column
                height: screen.height - 2 * preview.gap
                radius: preview.cornerRadius
                color: focused ? Qt.alpha(preview.theme.accent ?? Defaults.accent, 0.22) : Qt.alpha(preview.theme.foreground ?? Defaults.foreground, 0.10)
                border.width: focused ? 2 : 0
                border.color: preview.theme.accent ?? Defaults.accent
                Behavior on x { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
                Behavior on y { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
                Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
                Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
            }
        }
    }
}
