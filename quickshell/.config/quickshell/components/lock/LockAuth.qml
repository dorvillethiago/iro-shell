import QtQuick
import Quickshell
import Quickshell.Services.Pam

// Checks the password with PAM, as swaylock does. One attempt at a time.
Scope {
    id: auth
    property string password: ""     // what is being typed, shared by every monitor
    property string message: ""
    property bool checking: false
    property bool passed: false      // the right one: what shows stays as it is while it leaves
    property int failures: 0
    signal succeeded()
    signal failed()

    onPasswordChanged: if (password !== "") {
        message = "";
        passed = false;
    }

    function submit(): void {
        if (checking || password === "") return;
        checking = true;
        if (!pam.start()) fail("Couldn't check the password");
    }

    // Drops what was typed and any message.
    function forget(): void {
        if (checking) return;
        password = "";
        message = "";
        passed = false;
    }

    function fail(why): void {
        checking = false;
        password = "";
        failures++;
        message = why;
        failed();
    }

    PamContext {
        id: pam
        config: "swaylock"
        // Asks for the password; anything else it says, such as a lockout, is shown.
        onPamMessage: {
            if (responseRequired) respond(auth.password);
            else if (message !== "") auth.message = message;
        }
        onCompleted: result => {
            if (result === PamResult.Success) {
                auth.passed = true;
                auth.checking = false;
                auth.password = "";
                auth.succeeded();
            } else {
                auth.fail(result === PamResult.MaxTries ? "Too many attempts" : auth.message || "Wrong password");
            }
        }
        onError: auth.fail("Couldn't check the password")
    }
}
