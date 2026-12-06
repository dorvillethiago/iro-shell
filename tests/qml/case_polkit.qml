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
        }
    })
}
