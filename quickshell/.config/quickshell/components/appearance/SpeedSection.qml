import QtQuick
import ".."
import "../settings"

// Animation speed, with a block that moves at the chosen speed.
ChoiceSection {
    id: section
    title: "Animation speed"
    value: current === 0 ? "Instant" : Math.round(240 * current) + " ms"
    valueFace: current === 0 ? "sans" : "mono"   // "Instant" is a word
    choices: [{ label: "Off", value: 0 }, { label: "Fast", value: 0.6 }, { label: "Normal", value: 1 }, { label: "Smooth", value: 1.4 }]
    // This runs before the page updates `current`, so the preview uses the clicked value.
    onChosen: v => {
        block.speed = v;
        block.movedRight = !block.movedRight;
    }

    Rectangle {
        width: parent.width
        height: 18
        radius: (section.theme.border_radius ?? 16) === 0 ? 0 : 9
        color: section.theme.surface_variant ?? Defaults.surfaceVariant

        Rectangle {
            id: block
            property bool movedRight: false
            property real speed: 1
            width: 28
            height: 12
            radius: (section.theme.border_radius ?? 16) === 0 ? 0 : 6
            anchors.verticalCenter: parent.verticalCenter
            color: section.theme.accent ?? Defaults.accent
            x: movedRight ? parent.width - width - 3 : 3
            Behavior on x { NumberAnimation { duration: Math.round(240 * block.speed); easing.type: Motion.easeStandard } }
        }
    }
}
