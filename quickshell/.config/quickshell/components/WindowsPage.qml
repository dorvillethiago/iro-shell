import QtQuick
import "."
import "settings"
import "windows"

// How niri lays out and focuses windows. Every change applies at once.
Item {
    id: page
    property var themeData: ({})
    readonly property string statusMessage: UserSettings.error
    readonly property alias flickable: flick

    function refresh(): void {
        footer.confirming = false;
        UserSettings.load();
    }

    Flickable {
        id: flick
        layer.enabled: visibleArea.heightRatio < 1.0
        layer.effect: ScrollFade { view: flick }
        anchors.top: parent.top
        anchors.bottom: footer.top
        anchors.left: parent.left
        anchors.right: parent.right
        contentWidth: width
        contentHeight: sections.implicitHeight
        bottomMargin: 20   // so the last row doesn't end on the footer's line
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        visible: UserSettings.ready

        Column {
            id: sections
            width: parent.width - 12
            spacing: 24

            LayoutPreview {
                theme: page.themeData
                gaps: gapSection.shown
                columnWidth: UserSettings.values.column_width ?? "half"
                center: UserSettings.values.center ?? "never"
            }
            SliderSection {
                id: gapSection
                theme: page.themeData
                title: "Gaps"
                description: "Space between windows and around them"
                value: Math.round(shown) + " px"
                from: 0
                to: 48
                step: 2
                current: UserSettings.values.gaps ?? 16
                onChosen: v => UserSettings.set("gaps", v)
            }
            ChoiceSection {
                theme: page.themeData
                title: "New window width"
                description: "How much of the screen a window takes when it opens"
                choices: [{ label: "Third", value: "third" }, { label: "Half", value: "half" }, { label: "Two thirds", value: "two-thirds" }, { label: "Full", value: "full" }]
                current: UserSettings.values.column_width
                onChosen: v => UserSettings.set("column_width", v)
            }
            ChoiceSection {
                theme: page.themeData
                title: "Center the focused window"
                choices: [{ label: "Never", value: "never" }, { label: "When it doesn't fit", value: "on-overflow" }, { label: "Always", value: "always" }]
                current: UserSettings.values.center
                onChosen: v => UserSettings.set("center", v)
            }
            ToggleSection {
                theme: page.themeData
                title: "Center a window that is alone"
                description: "A single window on a workspace sits in the middle, not at the left edge"
                on: UserSettings.values.center_single ?? true
                onToggled: on => UserSettings.set("center_single", on)
            }
            ToggleSection {
                theme: page.themeData
                title: "Focus follows the pointer"
                description: "Only windows that are fully on screen, so the view never moves"
                on: UserSettings.values.focus_follows ?? false
                onToggled: on => UserSettings.set("focus_follows", on)
            }
            ToggleSection {
                theme: page.themeData
                title: "Pointer follows the focus"
                description: "The pointer jumps to a window focused from the keyboard"
                on: UserSettings.values.pointer_follows ?? false
                onToggled: on => UserSettings.set("pointer_follows", on)
            }
        }
    }

    ScrollPill {
        anchors.right: parent.right
        view: flick
        theme: page.themeData
    }

    ResetFooter {
        id: footer
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.bottomMargin: -8
        theme: page.themeData
        changes: UserSettings.changes("windows")
        busy: UserSettings.saving
        question: "Restore every window setting?"
        onRestored: UserSettings.reset("windows")
    }
}
