pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Every password the session asks for, in one place, one at a time:
//   polkit's: an app wants an admin action (PolkitDialog's agent hands over its AuthFlow)
//   sudo's: a command in the terminal runs as administrator (scripts/askpass.py asks over IPC
//           and listens on a socket of its own; the answer goes there, and nowhere else)
// polkit's comes first; sudo's wait their turn. Where it shows is the layout's business: the
// island asks in itself (Frame.ownsPasswords), otherwise PolkitDialog asks over the desktop.
Singleton {
    id: root

    property var flow: null     // polkit's AuthFlow, or null; tests give a stand-in
    property var sudo: []       // asks from askpass.py, oldest first: { path, command, retry }

    readonly property bool polkitOpen: flow !== null && !flow.isCompleted
    readonly property string kind: polkitOpen ? "polkit" : sudo.length > 0 ? "sudo" : ""
    readonly property bool asking: kind !== ""

    // What the prompt shows, kept while it fades out once the request is gone
    property string title: ""
    property string detail: ""      // sudo: the command; mono
    property string iconName: ""
    property string screenName: ""  // where it asks: the screen with niri's focused workspace

    // Where the typing goes; shaped for PasswordField
    readonly property Typing typing: Typing {}
    component Typing: QtObject {
        property string password: ""
        property string message: ""
        property bool checking: false
        signal failed()
        onPasswordChanged: if (password !== "") message = ""

        function submit(): void {
            if (checking || password === "")
                return;
            if (root.kind === "polkit") {
                if (!root.flow.isResponseRequired)
                    return;
                checking = true;
                root.flow.submit(password);
            } else if (root.kind === "sudo" && link.connected) {
                checking = true;
                root.answeredAt = Date.now();
                link.write("ok " + password + "\n");
                link.flush();
            } else {
                return;
            }
            password = "";
        }
        function reset(): void {
            password = "";
            message = "";
            checking = false;
        }
    }

    function cancel(): void {
        if (kind === "polkit") {
            flow.cancelAuthenticationRequest();
        } else if (kind === "sudo") {
            if (link.connected) {
                link.write("cancel\n");
                link.flush();
            }
            drop(sudo[0].path);
        }
    }

    // From askpass.py, over IPC. Only its own sockets: in the private folder, named for its pid.
    function ask(path: string, command: string, retry: bool): void {
        if (!/\/iro-askpass\/\d+\.sock$/.test(path) || path.includes("/../") || sudo.some(s => s.path === path))
            return;
        sudo = sudo.concat([{ path: path, command: command.trim().slice(0, 200), retry: retry }]);
    }
    function drop(path: string): void {
        sudo = sudo.filter(s => s.path !== path);
    }

    function focusedScreen(): string {
        const ws = Object.values(Niri.workspaces).find(w => w.is_focused);
        return Quickshell.screens.find(s => s.name === ws?.output)?.name ?? Quickshell.screens[0]?.name ?? "";
    }

    // A new request: fresh typing, its words, its screen. polkit's flows are new objects each
    // time; sudo's tries are new asks (a retry says the last password was wrong).
    property int flowSerial: 0
    // When sudo's last answer was sent: sudo doesn't say if it was right, and asks again in a
    // couple of seconds if not, so a layout can keep quiet meanwhile
    property double answeredAt: 0
    property string shownKey: ""
    onFlowChanged: {
        flowSerial++;
        refresh();
    }
    onPolkitOpenChanged: refresh()
    onSudoChanged: {
        refresh();
        connectFirst();
    }
    function refresh(): void {
        // from the sources, not kind: a handler can run before the bindings have followed
        const polkit = flow !== null && !flow.isCompleted;
        const key = polkit ? "polkit" + flowSerial : sudo.length > 0 ? sudo[0].path : "";
        if (key === shownKey)
            return;
        shownKey = key;
        typing.reset();
        if (key === "")
            return;
        screenName = focusedScreen();
        if (polkit) {
            title = flow.message;
            detail = "";
            iconName = flow.iconName;
        } else {
            const s = sudo[0];
            title = "Run as administrator";
            detail = s.command;
            iconName = "utilities-terminal";
            if (s.retry) {
                typing.message = "Wrong password";
                Qt.callLater(typing.failed);
            }
        }
    }

    Connections {
        target: root.polkitOpen ? root.flow : null
        function onAuthenticationFailed(): void {
            root.typing.checking = false;
            root.typing.password = "";
            root.typing.message = "Wrong password";
            root.typing.failed();
        }
        function onIsResponseRequiredChanged(): void {
            if (root.flow.isResponseRequired)
                root.typing.checking = false;
        }
        function onSupplementaryMessageChanged(): void {
            if (root.flow.supplementaryIsError && root.flow.supplementaryMessage !== "")
                root.typing.message = root.flow.supplementaryMessage;
        }
    }

    // The oldest sudo ask's socket. It stays connected while polkit's shows: askpass.py takes a
    // closed connection for the shell gone, and asks in the terminal.
    function connectFirst(): void {
        const path = sudo.length > 0 ? sudo[0].path : "";
        if (path === link.path && (link.connected || path === ""))
            return;
        switching = true;
        link.connected = false;
        link.path = path;
        switching = false;
        if (path !== "")
            link.connected = true;
    }
    property bool switching: false
    Socket {
        id: link
        // Closed by askpass.py once it has its answer, or when it ends (Ctrl+C in the terminal)
        onConnectionStateChanged: if (!connected && !root.switching && path !== "") root.drop(path)
        onError: if (!connected && !root.switching && path !== "") root.drop(path)
    }
}
