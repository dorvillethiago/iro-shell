import QtQuick
import ".."
import "../settings"

// Night light: off, between two times, or always, and how warm.
Column {
    id: section
    required property var theme
    readonly property var values: UserSettings.values
    readonly property string mode: values.night_mode ?? "off"
    width: parent?.width ?? 0

    ChoiceSection {
        theme: section.theme
        title: "Night light"
        description: "Warmer colors, easier on the eyes in the dark"
        choices: [{ label: "Off", value: "off" }, { label: "At night", value: "scheduled" }, { label: "Always", value: "always" }]
        current: section.mode
        onChosen: v => UserSettings.set("night_mode", v)
    }
    Unfold {
        open: section.mode !== "off"
        gap: 16
        Column {
            width: parent?.width ?? 0

            Unfold {
                open: section.mode === "scheduled"
                gap: 0
                Column {
                    width: parent?.width ?? 0
                    spacing: 16
                    bottomPadding: 16
                    SliderSection {
                        theme: section.theme
                        title: "From"
                        value: UserSettings.formatTime(Math.round(shown))
                        from: 1020
                        to: 1410
                        step: 30
                        current: section.values.night_start ?? 1200
                        onChosen: v => UserSettings.set("night_start", v)
                    }
                    SliderSection {
                        theme: section.theme
                        title: "Until"
                        value: UserSettings.formatTime(Math.round(shown))
                        from: 240
                        to: 600
                        step: 30
                        current: section.values.night_end ?? 420
                        onChosen: v => UserSettings.set("night_end", v)
                    }
                }
            }
            SliderSection {
                theme: section.theme
                title: "Warmth"
                description: "Lower is warmer"
                value: Math.round(shown) + " K"
                from: 2500
                to: 6000
                step: 100
                current: section.values.night_temp ?? 4000
                onChosen: v => UserSettings.set("night_temp", v)
            }
        }
    }
}
