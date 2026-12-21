import QtQuick
import ".."
import "../settings"

// How niri opens windows, with a small desktop that plays the style just clicked. The
// preview imitates niri's shaders in QML: Ink only hints at the real one.
ChoiceSection {
    id: section
    property real speed: Motion.speedFactor   // the shell's own pace, so the preview matches it
    readonly property var styles: [
        { label: "Grow", value: "grow", about: "Windows grow slightly as they fade in" },
        { label: "Slide", value: "slide", about: "Windows slide in from the side they open on" },
        { label: "Ink", value: "ink", about: "Windows spread out in the accent color" },
        { label: "Bounce", value: "bounce", about: "Windows grow in with a small bounce" }
    ]
    title: "Window animation"
    description: (styles.find(s => s.value === current) ?? styles[0]).about
    choices: styles
    // This runs before the page updates `current`, so the preview plays the clicked style.
    onChosen: v => opening.play(v)

    Rectangle {
        id: stage
        readonly property real corner: (section.theme.border_radius ?? 16) === 0 ? 0 : 6
        width: parent.width
        height: 72
        radius: (section.theme.border_radius ?? 16) === 0 ? 0 : 9
        color: section.theme.surface_variant ?? Defaults.surfaceVariant
        clip: true

        Rectangle {   // the window that was already open
            x: 10
            y: 10
            width: stage.width / 2 - 15
            height: stage.height - 20
            radius: stage.corner
            color: section.theme.surface ?? Defaults.surface
            border.color: section.theme.border ?? Defaults.border
        }

        Rectangle {
            id: opening
            property string style: ""
            property real shift: 0
            readonly property real restX: stage.width / 2 + 5
            x: restX + shift
            y: 10
            width: stage.width / 2 - 15
            height: stage.height - 20
            radius: stage.corner
            color: section.theme.surface ?? Defaults.surface
            border.color: section.theme.accent ?? Defaults.accent

            Rectangle {   // Ink's tint, fading into the window
                id: tint
                anchors.fill: parent
                radius: parent.radius
                color: section.theme.accent ?? Defaults.accent
                opacity: 0
            }

            function ms(base: int): int {
                return Math.round(base * section.speed);
            }

            // niri's open animation of each style, from niri_animations.py.
            function play(style: string): void {
                run.stop();
                opening.style = style;
                const slide = style === "slide", ink = style === "ink", bounce = style === "bounce";
                fade.duration = ms(slide ? 280 : ink ? 340 : bounce ? 120 : 220);
                grow.from = bounce ? 0.92 : ink ? 0.9 : slide ? 1 : 0.96;
                grow.duration = ms(bounce ? 300 : ink ? 340 : 220);
                grow.easing.type = bounce ? Easing.OutBack : Motion.easeStandard;
                move.from = slide ? 40 : 0;
                move.duration = ms(280);
                wash.from = ink ? 0.35 : 0;
                wash.duration = ms(340);
                run.start();
            }

            ParallelAnimation {
                id: run
                NumberAnimation { id: fade; target: opening; property: "opacity"; from: 0; to: 1; easing.type: Motion.easeStandard }
                NumberAnimation { id: grow; target: opening; property: "scale"; to: 1; easing.overshoot: Motion.overshootSubtle }
                NumberAnimation { id: move; target: opening; property: "shift"; to: 0; easing.type: Easing.OutExpo }
                NumberAnimation { id: wash; target: tint; property: "opacity"; to: 0; easing.type: Motion.easeStandard }
            }
        }
    }
}
