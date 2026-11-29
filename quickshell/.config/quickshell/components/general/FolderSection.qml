import QtQuick
import ".."
import "../settings"

// Where screenshots go: a path to type, saved with Enter or the button.
SettingsSection {
    id: section
    readonly property string current: UserSettings.values.screenshot_dir ?? ""
    readonly property bool edited: input.text.trim() !== current

    title: "Screenshot folder"
    description: "Made if it doesn't exist yet"
    onCurrentChanged: show()

    function show(): void {
        input.text = current;
    }
    function save(): void {
        UserSettings.set("screenshot_dir", input.text.trim());
    }

    Item {
        width: parent.width
        height: input.height

        Field {
            id: input
            theme: section.theme
            anchors.left: parent.left
            anchors.right: button.left
            anchors.rightMargin: 8
            face: "mono"
            label: "Folder"
            placeholder: UserSettings.defaultScreenshotDir
            onSubmitted: section.save()
        }
        SettingsButton {
            id: button
            theme: section.theme
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 34
            text: "Save"
            enabled: section.edited
            onClicked: section.save()
        }
    }
}
