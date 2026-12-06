import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit
import "."
import "lock"

// The polkit agent: when an app asks for an admin action, it asks for the password over the
// blurred desktop, the way the lock screen does. polkit queues requests and shows one at a time;
// a wrong password starts a new attempt by itself.
PanelWindow {
    id: dialog
    property var themeData: ({})
    property var flow: agent.flow    // the AuthFlow being asked, or null; tests give a stand-in
    readonly property bool isOpen: flow !== null && !flow.isCompleted
    // What the closing dialog keeps showing while it fades, once the request is gone
    property string message: ""
    property string iconName: ""

    // Where the typing goes; shaped for PasswordField
    QtObject {
        id: typing
        property string password: ""
        property string message: ""
        property bool checking: false
        signal failed()
        onPasswordChanged: if (password !== "") message = ""

        function submit(): void {
            if (checking || password === "" || !dialog.flow || !dialog.flow.isResponseRequired) return;
            checking = true;
            dialog.flow.submit(password);
            password = "";
        }
        function reset(): void {
            password = "";
            message = "";
            checking = false;
        }
    }

    PolkitAgent { id: agent }

    onFlowChanged: {
        typing.reset();
        if (!flow) return;
        message = flow.message;
        iconName = flow.iconName;
        targetScreen = focusedScreen();
        input.forceActiveFocus();
    }
    Connections {
        target: dialog.flow
        function onAuthenticationFailed(): void {
            typing.checking = false;
            typing.password = "";
            typing.message = "Wrong password";
            typing.failed();
        }
        function onIsResponseRequiredChanged(): void {
            if (dialog.flow.isResponseRequired) typing.checking = false;
        }
        function onSupplementaryMessageChanged(): void {
            if (dialog.flow.supplementaryIsError && dialog.flow.supplementaryMessage !== "")
                typing.message = dialog.flow.supplementaryMessage;
        }
    }

    function cancel(): void {
        if (flow && !flow.isCompleted) flow.cancelAuthenticationRequest();
    }

    // The screen with niri's focused workspace, else the first
    property var targetScreen: null
    function focusedScreen(): var {
        const ws = Object.values(Niri.workspaces).find(w => w.is_focused);
        return Quickshell.screens.find(s => s.name === ws?.output) ?? Quickshell.screens[0] ?? null;
    }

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
        text: typing.password
        readOnly: typing.checking
        onTextEdited: typing.password = text
        onAccepted: typing.submit()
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
            readonly property string iconSource: dialog.iconName !== "" ? Quickshell.iconPath(dialog.iconName, true) : ""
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
            text: dialog.message
            textFormat: Text.PlainText
            color: Defaults.white
            font.family: Type.sans
            font.pixelSize: Type.title
            font.weight: Type.strong
            lineHeight: 1.2
        }
        Item { width: 1; height: 4 }
        PasswordField {
            anchors.horizontalCenter: parent.horizontalCenter
            themeData: dialog.themeData
            auth: typing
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
