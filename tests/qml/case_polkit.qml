import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    PolkitDialog { id: dialog; themeData: ({ accent: "#00ffd0", urgent: "#ff0055" }) }
    FloatingWindow {
        implicitWidth: 300
        implicitHeight: 200
        Harness { id: t; cases: root.cases }
    }

    // Stands in for polkit's AuthFlow: records what is sent, and ends like the agent does
    Component {
        id: flowMaker
        QtObject {
            property string message: "Authentication is needed to mount Disk"
            property string iconName: ""
            property bool isCompleted: false
            property bool isResponseRequired: true
            property string supplementaryMessage: ""
            property bool supplementaryIsError: false
            property var sent: []
            property int cancels: 0
            signal authenticationFailed()
            function submit(value): void { sent = sent.concat([value]); isResponseRequired = false; }
            function cancelAuthenticationRequest(): void { cancels++; isCompleted = true; }
            // polkit says no, then starts a new attempt by itself
            function fail(): void { authenticationFailed(); isResponseRequired = true; }
            onIsCompletedChanged: if (isCompleted && dialog.flow === this) dialog.flow = null
        }
    }
    property var flow: null
    function ask(properties): void {
        root.flow = flowMaker.createObject(root, properties ?? {});
        dialog.flow = root.flow;
        t.wait(80);
    }
    function input(): var { return t.inputs(dialog.contentItem)[0]; }
    function field(): var { return t.find(dialog.contentItem, i => i.wrong !== undefined)[0]; }
    function dots(): int { return t.find(field(), i => t.isType(i, "QQuickRectangle") && i.width === 8 && i.height === 8).length; }
    function said(text): bool {
        return t.find(dialog.contentItem, i => i.text !== undefined && !t.isType(i, "QQuickTextInput") && String(i.text).includes(text)).length > 0;
    }
    function type(text): void { for (const ch of text) t.input.keyClick(ch); t.wait(30); }
    function closed(): void { t.wait(() => !dialog.visible); }

    // Stands in for askpass.py: listens on its socket, writes the line it gets to a file
    // ("hangup": ends at once, as when sudo is stopped with Ctrl+C)
    readonly property string listener: "import os,socket,sys\n"
        + "p,ready,out,mode=sys.argv[1:5]\n"
        + "os.makedirs(os.path.dirname(p),exist_ok=True)\n"
        + "s=socket.socket(socket.AF_UNIX); s.bind(p); s.listen(1)\n"
        + "open(ready,'w').write('ready')\n"
        + "c,_=s.accept()\n"
        + "if mode=='hangup': c.close(); sys.exit()\n"
        + "d=b''\n"
        + "while b'\\n' not in d:\n"
        + "    x=c.recv(99)\n"
        + "    if not x: break\n"
        + "    d+=x\n"
        + "open(out,'w').write(d.decode())\n"
    property int sudoCount: 0
    // Sockets in a short folder: a socket's path has to fit in 108 bytes, the test's home doesn't
    readonly property string sockets: "/tmp/iro-test-" + Date.now() + "/iro-askpass/"
    // A sudo ask, as askpass.py makes it; returns the file its answer goes to
    function askSudo(command, retry, mode): string {
        sudoCount++;
        const sock = root.sockets + (1000 + sudoCount) + ".sock";
        t.run("/usr/bin/python3", "-c", root.listener,   // the real one: the suites stub python3
              sock, t.home + "/ready" + sudoCount, t.home + "/answer" + sudoCount, mode ?? "answer");
        t.wait(() => t.read("ready" + root.sudoCount) === "ready");
        Passwords.ask(sock, command ?? "dnf install thing", retry ?? false);
        t.wait(80);
        return "answer" + sudoCount;
    }

    property var cases: ({
        "is closed until an app asks": function () {
            t.eq([dialog.isOpen, dialog.visible], [false, false]);
            root.ask();
            t.eq([dialog.isOpen, dialog.visible], [true, true]);
            t.ok(root.said("Authentication is needed to mount Disk"), "polkit's message");
            t.ok(root.said("Enter to allow, Escape to cancel"));
            t.ok(root.input().activeFocus, "takes the typing");
            t.eq(root.dots(), 0);
        },
        "Enter sends what was typed, once, and forgets it": function () {
            root.type("hunter2");
            t.eq(root.dots(), 7);
            t.input.keyClick(Qt.Key_Return);
            t.wait(30);
            t.eq(root.flow.sent, ["hunter2"]);
            t.eq([root.input().text, root.dots()], ["", 0], "nothing kept");
            t.input.keyClick(Qt.Key_Return);
            t.wait(30);
            t.eq(root.flow.sent.length, 1, "a second Enter sends nothing");
        },
        "typing waits while polkit checks": function () {
            root.type("abc");
            t.eq(root.dots(), 0);
            t.eq(root.flow.sent.length, 1);
        },
        "a wrong password says so, and typing again clears it": function () {
            root.flow.fail();
            t.wait(30);
            t.ok(root.said("Wrong password"));
            t.eq(root.field().wrong, true);
            t.eq(dialog.isOpen, true, "stays open for another try");
            root.type("x");
            t.eq([root.said("Wrong password"), root.field().wrong, root.dots()], [false, false, 1]);
            t.input.keyClick(Qt.Key_Return);
            t.wait(30);
            t.eq(root.flow.sent, ["hunter2", "x"]);
        },
        "Enter with nothing typed sends nothing": function () {
            root.flow.isResponseRequired = true;
            t.input.keyClick(Qt.Key_Return);
            t.wait(30);
            t.eq(root.flow.sent.length, 2);
        },
        "an error from polkit is shown, a note is not": function () {
            root.flow.supplementaryIsError = false;
            root.flow.supplementaryMessage = "Just a note";
            t.wait(30);
            t.eq(root.said("Just a note"), false);
            root.flow.supplementaryIsError = true;
            root.flow.supplementaryMessage = "Account locked";
            t.wait(30);
            t.ok(root.said("Account locked"));
        },
        "Escape cancels and closes": function () {
            const asked = root.flow;
            t.input.keyClick(Qt.Key_Escape);
            root.closed();
            t.eq([asked.cancels, dialog.isOpen, asked.sent.length], [1, false, 2]);
        },
        "a click outside cancels, a click on the field doesn't": function () {
            root.ask();
            const f = root.field();
            t.input.mouseClick(f, 10, 10);
            t.wait(50);
            t.eq([root.flow.cancels, dialog.isOpen], [0, true]);
            const scrim = t.find(dialog.contentItem, i => t.isType(i, "Scrim"))[0];
            t.input.mouseClick(scrim, 5, 5);
            root.closed();
            t.eq(root.flow.cancels, 1);
        },
        "the next request starts clean": function () {
            root.ask();
            root.type("old");
            root.flow.fail();
            t.wait(30);
            root.flow.isCompleted = true;     // polkit ended it
            root.ask({ message: "Authentication is needed to change the time" });
            t.eq([root.dots(), root.said("Wrong password"), root.field().wrong], [0, false, false]);
            t.ok(root.said("change the time"));
            t.eq(root.said("mount Disk"), false);
            t.ok(root.input().activeFocus);
        },
        "the password never shows as text": function () {
            root.type("s3cret");
            t.eq(root.said("s3cret"), false);
            t.eq(root.input().displayText, "");
            t.input.keyClick(Qt.Key_Escape);
            root.closed();
        },
        "sudo asks in the same place, with its command": function () {
            root.askSudo("dnf install thing");
            t.eq([dialog.isOpen, dialog.visible], [true, true]);
            t.ok(root.said("Run as administrator"));
            t.ok(root.said("dnf install thing"));
            t.eq(root.field().wrong, false);
            t.ok(root.input().activeFocus);
        },
        "Enter answers sudo on its socket only, and it closes": function () {
            root.type("hunter2");
            t.input.keyClick(Qt.Key_Return);
            t.wait(() => t.read("answer" + root.sudoCount) !== "");
            t.eq(t.read("answer" + root.sudoCount), "ok hunter2\n");
            root.closed();
            t.eq(Passwords.sudo.length, 0);
        },
        "Escape tells sudo no": function () {
            const answer = root.askSudo();
            t.input.keyClick(Qt.Key_Escape);
            t.wait(() => t.read(answer) !== "");
            t.eq(t.read(answer), "cancel\n");
            root.closed();
        },
        "sudo asking again says the password was wrong": function () {
            root.askSudo("dnf install thing", true);
            t.ok(root.said("Wrong password"));
            t.eq(root.field().wrong, true);
            root.type("x");
            t.eq(root.said("Wrong password"), false, "typing again clears it");
            t.input.keyClick(Qt.Key_Escape);
            root.closed();
        },
        "sudo stopped in the terminal closes it": function () {
            root.askSudo("ls", false, "hangup");
            root.closed();
            t.eq(Passwords.sudo.length, 0);
        },
        "polkit comes first, and sudo waits its turn": function () {
            const answer = root.askSudo("dnf upgrade");
            root.ask({ message: "Authentication is needed to mount Disk" });
            t.ok(root.said("mount Disk"));
            root.flow.isCompleted = true;
            t.wait(80);
            t.eq(dialog.isOpen, true);
            t.ok(root.said("dnf upgrade"));
            root.type("pw");
            t.input.keyClick(Qt.Key_Return);
            t.wait(() => t.read(answer) !== "");
            t.eq(t.read(answer), "ok pw\n", "still connected after waiting");
            root.closed();
        },
        "asks for sockets of anything but askpass are ignored": function () {
            Passwords.ask("/tmp/other.sock", "x", false);
            Passwords.ask(t.home + "/run/iro-askpass/../evil/1.sock", "x", false);
            t.wait(80);
            t.eq([Passwords.sudo.length, dialog.isOpen], [0, false]);
            t.run("rm", "-rf", root.sockets.replace(/iro-askpass\/$/, ""));     // the last case
        }
    })
}
