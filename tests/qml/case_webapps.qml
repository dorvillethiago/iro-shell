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
        "opening the dialog puts the cursor in the address": function () {
            dlg.open();
            t.click(t.inputs(dlg)[1]);
            dlg.close();
            t.wait(() => !dlg.visible);
            dlg.open();
            t.wait(100);
            t.eq(t.inputs(dlg).map(i => i.activeFocus), [true, false], "address and name: no identifier to fill in");
        },
        "Enter without an address asks for it": function () {
            t.click(t.inputs(dlg)[1]);
            t.input.keyClick(Qt.Key_Return);
            t.ok(dlg.errorMessage.includes("URL"), dlg.errorMessage);
            t.eq(t.inputs(dlg)[0].activeFocus, true);
        },
        "adding runs webapp in Firefox and webapp names it": function () {
            t.type(t.inputs(dlg)[0], "figma.example.com");
            t.eq(t.find(dlg, i => t.isType(i, "ChoiceSection") && i.title === "Profile")[0].opacity, 0, "Firefox apps always have their own logins");
            t.clickText(dlg, "Add app");
            t.wait(() => !dlg.isOpen);
            t.eq(t.calls("webapp add"), ["webapp add https://figma.example.com --engine firefox"]);
            t.eq(root.created, ["made-by-webapp"]);
        },
        "Chromium offers the profile choice": function () {
            dlg.open();
            t.wait(60);
            t.type(t.inputs(dlg)[0], "chat.example.com");
            t.type(t.inputs(dlg)[1], "Team Chat");
            t.clickText(dlg, "Chromium");
            const profile = t.find(dlg, i => t.isType(i, "ChoiceSection") && i.title === "Profile")[0];
            t.wait(() => profile.opacity === 1 && profile.parent.height === profile.y + profile.implicitHeight);
            t.wait(100);   // the dialog lays itself out again on the next frame
            t.clickText(dlg, "Isolated");
            t.clickText(dlg, "Add app");
            t.wait(() => !dlg.isOpen);
            t.eq(t.calls("webapp add").pop(), "webapp add https://chat.example.com --engine chromium --title Team Chat --isolated");
        },
        "back on Firefox, a Chromium profile choice is left out": function () {
            dlg.open();
            t.wait(60);
            dlg.appUrl = "mail.example.com";
            dlg.engine = "chromium";
            dlg.isIsolated = true;
            dlg.engine = "firefox";
            dlg.submit();
            t.wait(() => !dlg.isOpen);
            t.eq(t.calls("webapp add").pop(), "webapp add https://mail.example.com --engine firefox");
        },
        "a failed add stays open and says why": function () {
            dlg.open();
            dlg.appUrl = "fail.example.com";
            dlg.submit();
            t.wait(() => dlg.errorMessage !== "");
            t.eq(dlg.errorMessage, "couldn't reach https://fail.example.com");
            t.eq(dlg.isOpen, true);
        },
        "a second Enter doesn't restart a running add": function () {
            const n = t.calls("webapp add").length;
            dlg.appUrl = "slow.example.com";
            dlg.submit();
            t.wait(() => t.calls("webapp add").length === n + 1);
            dlg.submit();
            t.wait(() => !dlg.isOpen);
            t.eq(t.calls("webapp add").length, n + 1);
            t.eq(t.calls("webapp-finished"), ["webapp-finished slow"]);
            t.eq(root.created.pop(), "example-slow");
        },
        "Add app does nothing until there is an address": function () {
            dlg.open();
            dlg.appTitle = "only-a-name";
            t.wait(60);
            t.clickText(dlg, "Add app");
            t.wait(100);
            t.ok(!t.calls("webapp add").some(c => c.includes("only-a-name")));
            t.eq(dlg.errorMessage, "", "the button is off, so it doesn't even complain");
            t.eq(dlg.isOpen, true);
        },
        "reopening starts with empty fields and Firefox": function () {
            t.type(t.inputs(dlg)[1], "typed");
            t.clickText(dlg, "Chromium");
            t.clickText(dlg, "Cancel");
            t.wait(() => !dlg.visible);
            dlg.open();
            t.wait(60);
            t.eq(t.inputs(dlg).map(i => i.text), ["", ""]);
            t.eq([dlg.engine, dlg.isIsolated], ["firefox", false]);
            dlg.close();
        },
        "clicking outside the dialog closes it, but not during an add": function () {
            dlg.open();
            t.wait(300);
            const scrim = t.find(dlg, i => t.isType(i, "Scrim"))[0];
            t.eq([scrim.dim, scrim.width, scrim.height], [0.65, dlg.width, dlg.height]);
            dlg.isExecuting = true;
            t.input.mouseClick(scrim, 4, 4);
            t.eq(dlg.isOpen, true);
            dlg.isExecuting = false;
            t.input.mouseClick(scrim, scrim.width / 2, scrim.height / 2);
            t.eq(dlg.isOpen, true);
            t.input.mouseClick(scrim, 4, 4);
            t.eq(dlg.isOpen, false);
            t.wait(() => !dlg.visible);
        },
        "opening an app doesn't kill a running sync": function () {
            t.wait(() => !page.isExecuting);
            page.syncAll();
            t.wait(() => t.calls("webapp sync").length === 1);
            page.openApp("chat");
            t.wait(() => t.calls("webapp-finished sync").length === 1);
            t.eq(t.calls("webapp open"), ["webapp open chat"]);
        },
        "cards show only badges that say something": function () {
            t.wait(() => page.webappsList.length === 10);
            const card = n => t.find(page, i => t.isType(i, "WebAppCard") && i.modelData.name === n)[0];
            const badges = n => t.find(card(n), i => t.isType(i, "Badge")).map(b => b.text);
            t.eq(badges("chat"), ["Running"]);
            t.eq(badges("notes"), ["Isolated"]);
            t.eq(badges("app-0"), []);
            t.ok(t.find(card("notes"), i => i.text === "notes").length === 1, "identifier shown when the title differs");
            t.ok(t.find(card("chat"), i => i.text === "chat").length === 0, "identifier hidden when the title says it");
        },
        "clicking a card opens the app": function () {
            const n = t.calls("webapp open chat").length;
            t.clickText(page, "Chat");
            t.wait(() => t.calls("webapp open chat").length === n + 1);
        },
        "one click on the trash icon removes nothing": function () {
            t.wait(() => !page.isExecuting);
            t.clickText(page, "󰆴");
            t.wait(200);
            t.eq(page.confirming, "chat");
            t.eq(t.calls("webapp remove"), []);
        },
        "a double-click on the trash icon removes nothing": function () {
            page.confirming = "";
            t.wait(60);
            const icon = t.textItem(page, "󰆴");
            const at = icon.mapToItem(stage, icon.width / 2, icon.height / 2);
            t.input.mouseClick(stage, at.x, at.y);
            t.wait(60);
            t.eq(page.confirming, "chat");
            t.input.mouseClick(stage, at.x, at.y);
            t.wait(200);
            t.eq(t.calls("webapp remove"), []);
            t.clickText(page, "󰆴");
            t.wait(60);
        },
        "cancel, another card or leaving the page drops the question": function () {
            t.clickText(page, "Cancel");
            t.wait(60);
            t.eq(page.confirming, "");
            t.clickText(page, "󰆴");
            t.wait(60);
            const opened = t.calls("webapp open").length;
            t.clickText(page, "App 0");
            t.wait(60);
            t.eq(page.confirming, "");
            t.clickText(page, "󰆴");
            t.wait(60);
            page.visible = false;
            page.visible = true;
            t.wait(60);
            t.eq(page.confirming, "");
            t.wait(200);
            t.eq(t.calls("webapp remove"), []);
            t.eq(t.calls("webapp open").length, opened, "dismissing must not open the other app");
        },
        "confirming removes that app": function () {
            t.clickText(page, "󰆴");
            t.wait(60);
            t.clickText(page, "Remove");
            t.wait(() => t.calls("webapp remove").length === 1);
            t.eq(t.calls("webapp remove"), ["webapp remove chat"]);
            t.eq(page.confirming, "");
        },
        "a failed removal shows the reason": function () {
            t.wait(() => !page.isExecuting);
            page.removeApp("missing");
            t.wait(() => page.statusMessage.startsWith("Error"));
            t.eq(page.statusMessage, "Error: webapp: unknown web app 'missing'");
        }
    })
}
