pragma ComponentBehavior: Bound

import QtQuick
import "."
import "settings"

// How the desktop is arranged: the layout (preset), and that layout's own options, drawn from
// its preset.json, so a new layout's options show here without changing this page.
Item {
    id: page
    property var themeData: ({})
    readonly property string statusMessage: UserSettings.error
    readonly property alias flickable: flick

    readonly property string current: UserSettings.values.preset ?? "frame"
    readonly property var preset: UserSettings.presets.find(p => p.id === current) ?? null
    readonly property var options: preset?.options ?? []
    // The options as the page shows them: one block each, and one block for each group, where
    // its first option was
    readonly property var blocks: {
        const out = [];
        for (const o of options) {
            if (!o.group) {
                out.push({ option: o });
                continue;
            }
            const block = out.find(b => b.group === o.group);
            if (block) block.options.push(o);
            else out.push({ group: o.group, options: [o] });
        }
        return out;
    }
    function keyOf(option): string {
        return "preset_" + current + "_" + option.key;
    }

    // A preset's options as saved, its defaults where nothing is
    function optionsOf(preset): var {
        const out = {};
        for (const o of preset?.options ?? [])
            out[o.key] = UserSettings.values["preset_" + preset.id + "_" + o.key] ?? o.default;
        return out;
    }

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

            // The layouts, each as a small picture of the desktop it makes (its Preview.qml),
            // with its own options as they are saved
            SettingsSection {
                id: layoutChoice
                theme: page.themeData
                title: "Layout"
                description: page.preset?.about ?? ""

                Flow {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: UserSettings.presets
                        OptionButton {
                            id: tile
                            required property var modelData
                            readonly property real inset: 10
                            theme: page.themeData
                            width: (layoutChoice.width - 8) / 2
                            height: preview.height + 2 * inset + 26
                            text: modelData.name
                            textOffset: height / 2 - inset - 13
                            selected: modelData.id === page.current
                            onClicked: UserSettings.set("preset", modelData.id)

                            Loader {
                                id: preview
                                x: tile.inset
                                y: tile.inset
                                width: tile.width - 2 * tile.inset
                                height: Math.round(width * 9 / 16)
                                source: Qt.resolvedUrl("../presets/" + tile.modelData.id + "/Preview.qml")   // sized to the Loader
                            }
                            Binding { target: preview.item; property: "theme"; value: page.themeData; when: preview.item !== null }
                            Binding { target: preview.item; property: "options"; value: page.optionsOf(tile.modelData); when: preview.item !== null }
                            Binding { target: preview.item; property: "wallpaper"; value: page.themeData.wallpaper ?? ""; when: preview.item !== null }
                        }
                    }
                }
            }

            Repeater {
                model: page.blocks
                Loader {
                    id: block
                    required property var modelData
                    readonly property var option: modelData.option ?? null
                    readonly property string key: option ? page.keyOf(option) : ""
                    width: sections.width
                    sourceComponent: modelData.group ? group : (option.switch ? toggle : choice)

                    Component {
                        id: choice
                        ChoiceSection {
                            theme: page.themeData
                            title: block.option.label
                            choices: block.option.choices.map(c => ({ label: c[1], value: c[0] }))
                            current: UserSettings.values[block.key] ?? block.option.default
                            onChosen: v => UserSettings.set(block.key, v)
                        }
                    }
                    Component {
                        id: toggle
                        ToggleSection {
                            theme: page.themeData
                            title: block.option.label
                            on: UserSettings.values[block.key] ?? block.option.default
                            onToggled: on => UserSettings.set(block.key, on)
                        }
                    }
                    // A group: its name, then a row for each of its switches
                    Component {
                        id: group
                        SettingsSection {
                            theme: page.themeData
                            title: block.modelData.group
                            Column {
                                width: parent.width
                                spacing: 10
                                Repeater {
                                    model: block.modelData.options
                                    Item {
                                        id: row
                                        required property var modelData
                                        readonly property string key: page.keyOf(modelData)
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
                                            on: UserSettings.values[row.key] ?? row.modelData.default
                                            onClicked: UserSettings.set(row.key, !on)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Label {
                theme: page.themeData
                role: "caption"
                visible: page.preset !== null && page.options.length === 0
                text: "This layout has nothing else to set"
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
        changes: UserSettings.changes("preset_" + page.current)
        busy: UserSettings.saving
        question: "Restore the " + (page.preset?.name ?? "layout") + " layout's options?"
        onRestored: UserSettings.reset("preset_" + page.current)
    }
}
