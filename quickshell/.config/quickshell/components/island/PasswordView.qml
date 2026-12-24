import QtQuick
import Quickshell
import ".."
import "../lock"

// The island asking for a password (Passwords): an app's admin action (polkit) or a command in
// the terminal (sudo). Who asks and what for, the lock screen's field, and how to answer.
// Enter allows, Escape or a click beside it cancels.
Item {
    id: view
    property bool active: false
    property var theme: ({})
    readonly property color fg: theme.foreground ?? Defaults.foreground
    readonly property color muted: theme.foreground_muted ?? Defaults.foregroundMuted
    readonly property color accent: theme.accent ?? Defaults.accent
    readonly property var typing: Passwords.typing

    implicitWidth: 400
    implicitHeight: column.implicitHeight

    // It leaves as a whole; who asks arrives first, then the field and the hint, once the island is wide enough
    opacity: active ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
        id: fade
        NumberAnimation { duration: fade.targetValue === 0 ? Motion.durInstant : 0; easing.type: Motion.easeExit }
    }
    Arrival { id: arrival; shown: view.active; lead: 115 }

    onActiveChanged: if (active) input.forceActiveFocus()
    Connections {
        target: Passwords
        function onShownKeyChanged(): void {
            if (view.active) input.forceActiveFocus();
        }
    }

    // Takes the typing. Never shown, so the password can't be selected or read from the screen.
    TextInput {
        id: input
        width: 1
        height: 1
        opacity: 0
        font.family: Type.sans
        focus: view.active
        echoMode: TextInput.NoEcho
        maximumLength: 512
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        text: view.typing.password
        readOnly: view.typing.checking
        onTextEdited: view.typing.password = text
        onAccepted: view.typing.submit()
        Keys.onEscapePressed: Passwords.cancel()
    }

    Column {
        id: column
        width: parent.width
        spacing: 14

        Row {
            width: parent.width
            spacing: 14
            // The app's icon when it names one that exists, else a shield
            Item {
                id: icon
                opacity: arrival.at(0, 210)
                transform: Translate { y: 6 * (1 - arrival.at(0, 210)) }
                readonly property string source: Passwords.iconName !== "" ? Quickshell.iconPath(Passwords.iconName, true) : ""
                width: 36
                height: 36
                anchors.verticalCenter: parent.verticalCenter
                Image {
                    anchors.fill: parent
                    visible: icon.source !== ""
                    source: icon.source
                    sourceSize: Qt.size(72, 72)
                    fillMode: Image.PreserveAspectFit
                }
                Text {
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    visible: icon.source === ""
                    text: "󰒃"
                    color: view.accent
                    font.family: Type.glyphs
                    font.pixelSize: 30
                }
            }
            Column {
                width: parent.width - icon.width - parent.spacing
                opacity: arrival.at(30, 210)
                transform: Translate { y: 6 * (1 - arrival.at(30, 210)) }
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Text {
                    width: parent.width
                    text: Passwords.title
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    color: view.fg
                    font.family: Type.sans
                    font.pixelSize: Type.body
                    font.weight: Type.strong
                }
                // sudo's command, as typed
                Text {
                    width: parent.width
                    visible: Passwords.detail !== ""
                    text: Passwords.detail
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: view.muted
                    font.family: Type.mono
                    font.pixelSize: Type.caption
                }
            }
        }

        PasswordField {
            width: parent.width
            opacity: arrival.at(60, 210)
            transform: Translate { y: 6 * (1 - arrival.at(60, 210)) }
            themeData: view.theme
            auth: view.typing
        }

        Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            opacity: arrival.at(90, 210)
            transform: Translate { y: 6 * (1 - arrival.at(90, 210)) }
            text: "Enter to allow, Escape to cancel"
            color: view.muted
            font.family: Type.sans
            font.pixelSize: Type.caption
        }
    }
}
