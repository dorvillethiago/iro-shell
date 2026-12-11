import QtQuick
import ".."

// A window drawn over a wallpaper, in the colors it would give: its own accent and look
// where those follow the wallpaper (measured by wallpaper.py), else the saved ones.
Item {
    id: overlay

    property var measured: null
    property var themeData: ({})

    readonly property bool follows: Boolean(themeData.auto_accent) || Boolean(themeData.auto_look) || themeData.support === "wallpaper"
    // Until the picture is measured, nothing is shown rather than the wrong colors.
    readonly property bool ready: !follows || Boolean(measured)
    // A theme from before the step "none" went: the gray accent it gave
    readonly property bool oldNone: themeData.color === "none"
    readonly property string accent: themeData.auto_accent && measured && !oldNone ? measured.accent
        : oldNone ? ThemePalette.grayAccent : (themeData.chosen_accent ?? themeData.accent ?? Defaults.accent)
    readonly property var pick: themeData.auto_look && measured ? ThemePalette.choose(measured, accent)
        : [themeData.base ?? "minimal", themeData.color ?? "accent"]
    readonly property var colors: ThemePalette.apply(pick[0], accent, pick[1])
    // From this picture's colors where the support color follows the wallpaper
    readonly property string supportColor: ThemePalette.support(colors.accent, themeData.support ?? "off", measured?.hues ?? [])

    // In proportion to the picture
    readonly property real gap: Math.max(2, Math.round(width * 0.017))
    readonly property real cornerRadius: (themeData.border_radius ?? 16) === 0 ? 0 : Math.max(2, Math.round(width * 0.022))

    opacity: ready ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

    // A window: its surface, a line of text, a level in the support color and a button in the accent
    Rectangle {
        id: window
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: overlay.gap * 3
        anchors.bottomMargin: overlay.gap * 3
        width: Math.round(overlay.width * 0.22)
        height: Math.round(overlay.width * 0.12)
        radius: overlay.cornerRadius
        color: overlay.colors.base.surface_variant
        border.width: 1
        border.color: overlay.colors.base.border
        Behavior on color { ColorAnimation { duration: Motion.durNormal } }

        Rectangle {
            x: Math.round(window.width * 0.12)
            y: Math.round(window.height * 0.24)
            width: Math.round(window.width * 0.5)
            height: Math.max(2, Math.round(window.height * 0.09))
            radius: height / 2
            color: overlay.colors.base.foreground
            Behavior on color { ColorAnimation { duration: Motion.durNormal } }
        }
        Rectangle {
            x: Math.round(window.width * 0.12)
            y: Math.round(window.height * 0.42)
            width: Math.round(window.width * 0.4)
            height: Math.max(2, Math.round(window.height * 0.07))
            radius: height / 2
            color: overlay.supportColor
            Behavior on color { ColorAnimation { duration: Motion.durNormal } }
        }
        Rectangle {
            x: Math.round(window.width * 0.12)
            width: window.width - 2 * x
            height: Math.max(3, Math.round(window.height * 0.22))
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.round(window.height * 0.2)
            radius: height / 2
            color: overlay.colors.accent
            Behavior on color { ColorAnimation { duration: Motion.durNormal } }
        }
    }
}
