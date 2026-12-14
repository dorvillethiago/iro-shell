import QtQuick
import "."
import "input"
import "settings"

// Mouse, keyboard and touchpad. Every change applies at once.
Item {
    id: page
    property var themeData: ({})
    readonly property string statusMessage: UserSettings.error
    readonly property alias flickable: flick

    function refresh(): void {
        footer.confirming = false;
        layoutSection.settle();
        UserSettings.load();
    }

    function signed(value): string {
        return (value > 0 ? "+" : value < 0 ? "−" : "") + Math.abs(value).toFixed(1);
    }

    // Scrolls just far enough to show all of `item`.
    function reveal(item): void {
        const bottom = item.y + item.height;
        if (bottom > flick.contentY + flick.height) flick.contentY = bottom - flick.height;
        if (item.y < flick.contentY) flick.contentY = item.y;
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

            SliderSection {
                theme: page.themeData
                title: "Mouse speed"
                value: page.signed(shown)
                from: -1
                to: 1
                origin: 0
                step: 0.1
                current: UserSettings.values.mouse_speed ?? 0
                onChosen: v => UserSettings.set("mouse_speed", v)
            }
            ToggleSection {
                theme: page.themeData
                title: "Mouse acceleration"
                description: "The pointer goes further when you move the mouse faster"
                on: UserSettings.values.mouse_accel ?? false
                onToggled: on => UserSettings.set("mouse_accel", on)
            }
            ToggleSection {
                theme: page.themeData
                title: "Natural scrolling"
                description: "Content follows the wheel's direction"
                on: UserSettings.values.mouse_natural ?? false
                onToggled: on => UserSettings.set("mouse_natural", on)
            }

            LayoutSection {
                id: layoutSection
                theme: page.themeData
                onHeightChanged: if (open) page.reveal(layoutSection)   // it has only now grown
            }
            ChoiceSection {
                theme: page.themeData
                title: "Caps Lock key"
                choices: [{ label: "Caps Lock", value: "default" }, { label: "Escape", value: "escape" }, { label: "Ctrl", value: "ctrl" }]
                current: UserSettings.values.caps
                onChosen: v => UserSettings.set("caps", v)
            }
            SliderSection {
                theme: page.themeData
                title: "Key repeat delay"
                description: "How long to hold a key before it repeats"
                value: Math.round(shown) + " ms"
                from: 150
                to: 1000
                step: 50
                current: UserSettings.values.repeat_delay ?? 600
                onChosen: v => UserSettings.set("repeat_delay", v)
            }
            SliderSection {
                theme: page.themeData
                title: "Key repeat speed"
                value: Math.round(shown) + "/s"
                from: 5
                to: 80
                step: 5
                current: UserSettings.values.repeat_rate ?? 25
                onChosen: v => UserSettings.set("repeat_rate", v)
            }
            ToggleSection {
                theme: page.themeData
                title: "Num Lock at startup"
                on: UserSettings.values.numlock ?? false
                onToggled: on => UserSettings.set("numlock", on)
            }

            SliderSection {
                theme: page.themeData
                visible: UserSettings.hasTouchpad
                title: "Touchpad speed"
                value: page.signed(shown)
                from: -1
                to: 1
                origin: 0
                step: 0.1
                current: UserSettings.values.touchpad_speed ?? 0
                onChosen: v => UserSettings.set("touchpad_speed", v)
            }
            ToggleSection {
                theme: page.themeData
                visible: UserSettings.hasTouchpad
                title: "Tap to click"
                on: UserSettings.values.touchpad_tap ?? false
                onToggled: on => UserSettings.set("touchpad_tap", on)
            }
            ToggleSection {
                theme: page.themeData
                visible: UserSettings.hasTouchpad
                title: "Touchpad natural scrolling"
                on: UserSettings.values.touchpad_natural ?? false
                onToggled: on => UserSettings.set("touchpad_natural", on)
            }
            ToggleSection {
                theme: page.themeData
                visible: UserSettings.hasTouchpad
                title: "Off while typing"
                on: UserSettings.values.touchpad_dwt ?? false
                onToggled: on => UserSettings.set("touchpad_dwt", on)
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
        changes: UserSettings.changes("input")
        busy: UserSettings.saving
        question: "Restore every mouse, keyboard and touchpad setting?"
        onRestored: UserSettings.reset("input")
    }
}
