pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

// The main shortcuts, for someone new: straight on the wallpaper, behind the windows, until it is
// turned off in Settings > General. It takes no clicks and nothing in it moves, so it costs
// nothing at rest. tests/test_key_guide.py checks the keys against niri's configuration.
PanelWindow {
    id: guide

    required property var screenTarget
    property var themeData: ({})
    property int lift: 0     // what the island takes of the bottom edge

    readonly property var groups: [
        { name: "Open", rows: [
            { keys: "Super Space", text: "Apps" },
            { keys: "Super Enter", text: "Terminal" },
            { keys: "Super B", text: "Browser" },
            { keys: "Super E", text: "Files" },
            { keys: "Super S", text: "Control center" },
            { keys: "Super Shift S", text: "Settings" }
        ] },
        { name: "Windows", rows: [
            { keys: "Super ← →", text: "Go to the next one" },
            { keys: "Super Ctrl ← →", text: "Move it" },
            { keys: "Super R", text: "Wide or half" },
            { keys: "Super F", text: "Full width" },
            { keys: "Super T", text: "Let it float" },
            { keys: "Super Q", text: "Close" }
        ] },
        { name: "Desktop", rows: [
            { keys: "Super ↑ ↓", text: "Go to a workspace" },
            { keys: "Super O", text: "See everything" },
            { keys: "Super Shift W", text: "Wallpapers" },
            { keys: "Super P", text: "Screenshot" },
            { keys: "Super Alt L", text: "Lock" },
            { keys: "Super Shift /", text: "Every shortcut" }
        ] }
    ]

    readonly property color back: themeData.background ?? Defaults.background
    readonly property color fore: themeData.foreground ?? Defaults.foreground
    readonly property int capRadius: Math.min(8, Math.round((themeData.container_radius ?? 16) / 2))
    readonly property int side: 56
    // At login it comes after the wallpaper, not over a black screen
    readonly property bool wanted: UserSettings.values.key_guide === true && !WallpaperFade.chassisArriving && !WallpaperFade.loginFade

    screen: screenTarget
    color: "transparent"
    visible: content.opacity > 0
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "iro-key-guide"
    anchors {
        bottom: true
        left: true
        right: true
    }
    implicitHeight: Math.round(content.reach + 200)
    mask: Region {}

    component Words: Text {
        textFormat: Text.PlainText
        color: guide.fore
        font.family: Type.sans
        font.pixelSize: Type.heading
    }

    Item {
        id: content
        anchors.fill: parent
        opacity: guide.wanted ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Motion.durShellFade; easing.type: Motion.easeStandard }
        }

        // A narrow screen gets it smaller, never cut off
        readonly property real fit: Math.min(1, (width - 2 * guide.side) / Math.max(1, table.width))
        // Beside the groups when there is room, else under them
        readonly property bool hintBeside: guide.side + table.width * fit + 48 + hint.width + guide.side <= width
        readonly property real reach: guide.side + guide.lift + table.height * fit + (hintBeside ? 0 : hint.height + 20)

        // The theme's background, coming up from the edge, keeps the words readable on any picture
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(guide.back, 0) }
                GradientStop { position: 0.4; color: Qt.alpha(guide.back, 0.7) }
                GradientStop { position: 1; color: Qt.alpha(guide.back, 0.88) }
            }
        }

        Row {
            id: table
            x: guide.side
            y: content.height - content.reach
            spacing: 72
            scale: content.fit
            transformOrigin: Item.TopLeft

            Repeater {
                model: guide.groups
                Column {
                    id: group
                    required property var modelData
                    spacing: 10

                    Words {
                        text: group.modelData.name
                        font.pixelSize: Type.title
                        font.weight: Type.strong
                        bottomPadding: 6
                    }
                    Repeater {
                        model: group.modelData.rows
                        Row {
                            id: line
                            required property var modelData
                            spacing: 16

                            Item {
                                width: 158
                                height: 26
                                Row {
                                    spacing: 4
                                    Repeater {
                                        model: line.modelData.keys.split(" ")
                                        Rectangle {
                                            id: cap
                                            required property string modelData
                                            width: Math.max(height, capText.implicitWidth + 14)
                                            height: 26
                                            radius: guide.capRadius
                                            color: Qt.alpha(guide.back, 0.4)
                                            border.width: 1
                                            border.color: Qt.alpha(guide.fore, 0.2)
                                            Words {
                                                id: capText
                                                anchors.centerIn: parent
                                                text: cap.modelData
                                                font.pixelSize: Type.body
                                                font.weight: Font.Medium
                                            }
                                        }
                                    }
                                }
                            }
                            Words {
                                anchors.verticalCenter: parent.verticalCenter
                                text: line.modelData.text
                            }
                        }
                    }
                }
            }
        }

        Words {
            id: hint
            x: content.hintBeside ? content.width - guide.side - width : guide.side
            y: content.height - guide.side - guide.lift - height
            text: "Turn this guide off in Settings, General"
            opacity: 0.7
            font.pixelSize: Type.body
        }
    }
}
