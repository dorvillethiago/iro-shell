import QtQuick
import ".."

// Takes the typing. Never shown, so the password can't be selected or read from the screen.
TextInput {
    id: input
    required property LockAuth auth
    property bool sends: true    // Enter checks the password, Escape clears it

    width: 1
    height: 1
    opacity: 0
    font.family: Type.sans
    echoMode: TextInput.NoEcho
    maximumLength: 512
    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
    text: auth.password
    readOnly: auth.checking
    onTextEdited: auth.password = text
    onAccepted: if (sends) auth.submit()
    Keys.onEscapePressed: if (!auth.checking) auth.forget()
    onActiveFocusChanged: if (!activeFocus) forceActiveFocus()
}
