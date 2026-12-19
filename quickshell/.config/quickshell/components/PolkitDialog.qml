import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit
import "."
import "lock"

// The polkit agent, and where the session's passwords are asked (Passwords): when an app asks
// for an admin action, or sudo in the terminal, it asks over the blurred desktop, the way the
// lock screen does. polkit queues requests and shows one at a time; a wrong password starts a new
// attempt by itself. A layout that asks in its own place (the island) keeps it away.
PanelWindow {
    id: dialog
    property var themeData: ({})
    property var flow: agent.flow    // the AuthFlow being asked, or null; tests give a stand-in
    // sudo's passwords too (Passwords), unless the layout asks in its own place
    readonly property bool isOpen: Passwords.asking && !Frame.ownsPasswords(Passwords.screenName)
    readonly property var typing: Passwords.typing

    PolkitAgent { id: agent }
    Binding {
        target: Passwords
        property: "flow"
        value: dialog.flow
    }

    onIsOpenChanged: if (isOpen) input.forceActiveFocus()
    Connections {
        target: Passwords
        function onShownKeyChanged(): void {
            if (dialog.isOpen) input.forceActiveFocus();
        }
    }

    function cancel(): void {
        Passwords.cancel();
    }

    property var targetScreen: Quickshell.screens.find(s => s.name === Passwords.screenName) ?? null
    screen: targetScreen ?? (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-polkit-dialog"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    visible: isOpen || backdrop.opacity > 0.001

    // niri blurs everything behind the dimmed backdrop
    BackgroundEffect.blurRegion: Region {
        item: backdrop
    }

    Scrim {
        id: backdrop
        dim: 0.4
        opacity: dialog.isOpen ? 1 : 0
        onClicked: dialog.cancel()
        Behavior on opacity { NumberAnimation { duration: dialog.isOpen ? Motion.durNormal : Motion.durExit; easing.type: dialog.isOpen ? Motion.easeStandard : Motion.easeExit } }
    }

    MouseArea { anchors.fill: content }   // a click on the message or the field doesn't cancel

    // Takes the typing. Never shown, so the password can't be selected or read from the screen.
    TextInput {
        id: input
        width: 1
        height: 1
        opacity: 0
        font.family: Type.sans
        focus: true
        echoMode: TextInput.NoEcho
        maximumLength: 512
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        text: dialog.typing.password
        readOnly: dialog.typing.checking
        onTextEdited: dialog.typing.password = text
        onAccepted: dialog.typing.submit()
        Keys.onEscapePressed: dialog.cancel()
    }

    Column {
        id: content
        anchors.centerIn: parent
        anchors.verticalCenterOffset: dialog.isOpen ? 0 : 24
        spacing: 18
        opacity: dialog.isOpen ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: dialog.isOpen ? Motion.durFast : Motion.durExit; easing.type: dialog.isOpen ? Motion.easeStandard : Motion.easeExit } }
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: dialog.isOpen ? Motion.durNormal : Motion.durExit; easing.type: dialog.isOpen ? Motion.easeStandard : Motion.easeExit } }

        // The app's icon when it names one that exists, else a shield
        Item {
            readonly property string iconSource: Passwords.iconName !== "" ? Quickshell.iconPath(Passwords.iconName, true) : ""
            anchors.horizontalCenter: parent.horizontalCenter
            width: 40
            height: 40
            Image {
                anchors.fill: parent
                visible: parent.iconSource !== ""
                source: parent.iconSource
                sourceSize: Qt.size(80, 80)
                fillMode: Image.PreserveAspectFit
            }
            Text {
                anchors.centerIn: parent
                visible: parent.iconSource === ""
                text: "󰒃"
                color: dialog.themeData.accent ?? Defaults.accent
                font.family: Type.glyphs
                font.pixelSize: 36
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 460
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: Passwords.title
            textFormat: Text.PlainText
            color: Defaults.white
            font.family: Type.sans
            font.pixelSize: Type.title
            font.weight: Type.strong
            lineHeight: 1.2
        }
        // sudo's command, as typed
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, 560)
            visible: Passwords.detail !== ""
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: Passwords.detail
            textFormat: Text.PlainText
            color: Defaults.softWhite
            font.family: Type.mono
            font.pixelSize: Type.body
        }
        Item { width: 1; height: 4 }
        PasswordField {
            anchors.horizontalCenter: parent.horizontalCenter
            themeData: dialog.themeData
            auth: dialog.typing
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Enter to allow, Escape to cancel"
            color: Defaults.softWhite
            opacity: 0.8
            font.family: Type.sans
            font.pixelSize: Type.caption
        }
    }
}
