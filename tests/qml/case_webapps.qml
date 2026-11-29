import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    property var themeData: ({})
    property var created: []
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 700
        Item {
            id: stage
            anchors.fill: parent
            WebAppsPage { id: page; width: 700; height: 600 }
            CreateWebAppDialog { id: dlg; anchors.fill: parent; onAppCreated: name => root.created.push(name) }
            Harness { id: t; cases: root.cases }
        }
    }
    property var cases: ({
        "opening the dialog puts the cursor in the identifier": function* () {
            dlg.open();
            t.click(t.inputs(dlg)[2]);
            dlg.close();
            yield () => !dlg.visible;
            dlg.open();
            yield 100;
            t.eq(t.inputs(dlg).map(i => i.activeFocus), [true, false, false]);
        },
        "Enter with nothing filled in asks for the identifier": function* () {
            t.click(t.inputs(dlg)[2]);
            t.input.keyClick(Qt.Key_Return);
            t.ok(dlg.errorMessage.startsWith("Identifier"), dlg.errorMessage);
            t.eq(t.inputs(dlg).map(i => i.activeFocus), [true, false, false]);
        },
        "Enter without a URL moves to the URL field": function* () {
            t.type(t.inputs(dlg)[0], "figma");
            t.input.keyClick(Qt.Key_Return);
            t.ok(dlg.errorMessage.includes("URL"), dlg.errorMessage);
            t.eq(t.inputs(dlg)[2].activeFocus, true);
        },
        "adding runs webapp with the entered values": function* () {
            t.type(t.inputs(dlg)[2], "figma.example.com");
            t.clickText(dlg, "Isolated Profile");
            t.clickText(dlg, "Install & Register");
            yield () => !dlg.isOpen;
            t.eq(t.calls("webapp add"), ["webapp add figma https://figma.example.com --isolated"]);
            t.eq(root.created, ["figma"]);
        },
        "a failed add stays open and says why": function* () {
            dlg.open();
            dlg.appName = "fail";
            dlg.appUrl = "x.example.com";
            dlg.submit();
            yield () => dlg.errorMessage !== "";
            t.eq(dlg.errorMessage, "webapp: 'fail' already exists");
            t.eq(dlg.isOpen, true);
        },
        "a second Enter doesn't restart a running add": function* () {
            const n = t.calls("webapp add").length;
            dlg.appName = "slow";
            dlg.submit();
            yield () => t.calls("webapp add").length === n + 1;
            dlg.submit();
            yield () => !dlg.isOpen;
            t.eq(t.calls("webapp add").length, n + 1);
            t.eq(t.calls("webapp-finished"), ["webapp-finished slow"]);
        },
        "opening an app doesn't kill a running sync": function* () {
            yield () => !page.isExecuting;
            page.syncAll();
            yield () => t.calls("webapp sync").length === 1;
            page.openApp("chat");
            yield () => t.calls("webapp-finished sync").length === 1;
            t.eq(t.calls("webapp open"), ["webapp open chat"]);
        },
        "a failed removal shows the reason": function* () {
            yield () => !page.isExecuting;
            page.removeApp("missing");
            yield () => page.statusMessage.startsWith("Error");
            t.eq(page.statusMessage, "Error: webapp: unknown web app 'missing'");
        }
    })
}
