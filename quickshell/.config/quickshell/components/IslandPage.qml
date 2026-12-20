pragma ComponentBehavior: Bound

import QtQuick
import "."
import "settings"

// Island options: edge, shape, launcher style, and which moments show. Every change applies at once.
Item {
    id: page
    property var themeData: ({})
    readonly property string statusMessage: UserSettings.error
    readonly property alias flickable: flick

    readonly property var moments: [
        { key: "island_moment_volume", label: "Volume" },
        { key: "island_moment_brightness", label: "Brightness" },
        { key: "island_moment_notification", label: "Notifications" },
        { key: "island_moment_track", label: "Track change" },
        { key: "island_moment_capslock", label: "Caps Lock" }
    ]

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

            ChoiceSection {
                theme: page.themeData
                title: "Edge"
                choices: [{ label: "Top", value: "top" }, { label: "Bottom", value: "bottom" }]
                current: UserSettings.values.island_edge ?? "top"
                onChosen: v => UserSettings.set("island_edge", v)
            }

            ChoiceSection {
                theme: page.themeData
                title: "Shape"
                choices: [{ label: "Notch", value: "notch" }, { label: "Floating", value: "floating" }]
                current: UserSettings.values.island_shape ?? "notch"
                onChosen: v => UserSettings.set("island_shape", v)
            }

            ChoiceSection {
                theme: page.themeData
                title: "Launcher"
                choices: [{ label: "List", value: "list" }, { label: "Grid", value: "grid" }, { label: "Bar", value: "bar" }]
                current: UserSettings.values.island_launcher ?? "list"
                onChosen: v => UserSettings.set("island_launcher", v)
            }

            SettingsSection {
                theme: page.themeData
                title: "Moments"
                Column {
                    width: parent.width
                    spacing: 10
                    Repeater {
                        model: page.moments
                        Item {
                            id: row
                            required property var modelData
                            width: parent.width
                            height: 26
                            Label {
                                theme: page.themeData
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.label
                            }
                            Toggle {
                                theme: page.themeData
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                on: UserSettings.values[row.modelData.key] ?? true
                                onClicked: UserSettings.set(row.modelData.key, !on)
                            }
                        }
                    }
                }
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
        changes: UserSettings.changes("island")
        busy: UserSettings.saving
        question: "Restore the island's options?"
        onRestored: UserSettings.reset("island")
    }
}
