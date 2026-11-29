import QtQuick
import ".."
import "../settings"

// Keyboard layout: shows the current one and opens a list to change it. After a change there
// is a place to try it, and a way back.
SettingsSection {
    id: section
    readonly property string current: UserSettings.values.layout ?? ""
    readonly property string code: current === "" ? UserSettings.systemLayout : current
    readonly property string name: UserSettings.layoutName(code)
    property bool open: false
    property bool changed: false
    property string previous: ""

    readonly property int themeRadius: theme.border_radius ?? 16
    readonly property color fg: theme.foreground ?? Defaults.foreground

    title: "Keyboard layout"

    function show(): void {
        open = true;
        picker.begin();
    }
    function pick(id): void {
        open = false;
        if (id === current) return;
        previous = current;
        changed = true;
        trial.text = "";
        UserSettings.set("layout", id);
        trial.focusInput();
    }
    function undo(): void {
        changed = false;
        UserSettings.set("layout", previous);
    }
    function settle(): void {
        open = false;
        changed = false;
    }

    Column {
        width: parent.width
        Rectangle {
            id: selector
            width: parent.width
            height: 40
            scale: mouse.pressed ? 0.99 : 1
            Behavior on scale { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy } }
            radius: section.themeRadius === 0 ? 0 : Math.min(10, Math.round(section.themeRadius * 0.5))
            color: mouse.containsMouse || section.open ? (section.theme.surface_variant ?? Defaults.surfaceVariant) : "transparent"
            border.width: 1
            border.color: section.open ? (section.theme.accent ?? Defaults.accent) : (section.theme.border ?? Defaults.border)
            Behavior on color { ColorAnimation { duration: Motion.durFast } }
            Behavior on border.color { ColorAnimation { duration: Motion.durFast } }

            Label {
                id: layoutName
                theme: section.theme
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 300)
                text: section.name || "Unknown"
                textFormat: Text.PlainText
            }
            Badge {
                theme: section.theme
                anchors.left: layoutName.right
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                visible: section.current === ""
                text: "System default"
            }
            Label {
                theme: section.theme
                face: "mono"
                role: "caption"
                anchors.right: chevron.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: section.code.replace(":", " ")
                textFormat: Text.PlainText
            }
            Label {
                id: chevron
                theme: section.theme
                face: "glyphs"
                role: "icon"
                muted: true
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: "󰅀"
                rotation: section.open ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (section.open) section.open = false;
                    else section.show();
                }
            }
        }
        Unfold {
            open: section.open
            LayoutPicker {
                id: picker
                theme: section.theme
                current: section.current
                onPicked: id => section.pick(id)
                onDismissed: section.open = false
            }
        }
        Unfold {
            open: section.changed && !section.open && section.current !== section.previous
            gap: 12
            Item {
                width: parent.width
                height: trial.height

                Field {
                    id: trial
                    theme: section.theme
                    anchors.left: parent.left
                    anchors.right: undo.left
                    anchors.rightMargin: 8
                    label: "Try it"
                    placeholder: "Type here to check your keys"
                }
                SettingsButton {
                    id: undo
                    theme: section.theme
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 34
                    text: "Undo"
                    onClicked: section.undo()
                }
            }
        }
    }
}
