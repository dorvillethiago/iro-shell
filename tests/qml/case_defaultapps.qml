import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    FloatingWindow {
        implicitWidth: 600
        implicitHeight: 620
        Item {
            id: stage
            anchors.fill: parent
            DefaultAppsPage { id: page; width: 560; height: 600 }
            Harness { id: t; cases: root.cases }
        }
    }

    function row(kind): var {
        return t.find(page, i => t.isType(i, "KindRow") && i.modelData.kind === kind)[0];
    }
    function head(kind): var {
        return t.find(row(kind), i => t.isType(i, "QQuickMouseArea"))[0];
    }
    function options(kind): var {
        return t.find(row(kind), i => t.isType(i, "OptionButton"));
    }
    function option(kind, id): var {
        return options(kind).find(o => o.modelData.id === id);
    }
    function pick(kind, id): void {
        t.click(head(kind));
        t.wait(() => options(kind).length > 0);
        t.wait(60);
        t.click(option(kind, id));
    }
    readonly property string script: t.home + "/dotfiles/quickshell/.config/quickshell/scripts/default-apps.py"

    property var cases: ({
        "kinds without an app are left out, unless a shortcut opens them": function () {
            t.wait(() => page.kinds.length > 0);
            t.wait(60);
            t.eq(t.find(page, i => t.isType(i, "KindRow")).map(r => r.modelData.kind), ["browser", "files", "terminal", "text"]);
        },
        "a row says which app and which shortcut": function () {
            t.textItem(row("browser"), "Firefox");
            t.textItem(row("browser"), "Super+B");
            t.textItem(row("files"), "None installed");
            t.textItem(row("text"), "Not set");
        },
        "names from apps are shown as plain text": function () {
            t.eq(t.textItem(row("terminal"), "<b>Term</b>").textFormat, Text.PlainText);
        },
        "a row with nothing to choose doesn't unfold": function () {
            t.input.mouseClick(row("terminal"), 100, 20);
            t.input.mouseClick(row("files"), 100, 20);
            t.wait(60);
            t.eq(page.openKind, "");
        },
        "only one row is unfolded at a time, and clicking it again folds it": function () {
            t.click(head("browser"));
            t.eq(page.openKind, "browser");
            t.click(head("text"));
            t.eq(page.openKind, "text");
            t.wait(() => options("browser").length === 0 && options("text").length === 1);
            t.click(head("text"));
            t.wait(() => options("text").length === 0);
        },
        "the choices are the apps, with the current one selected": function () {
            t.click(head("browser"));
            t.wait(() => options("browser").length === 2);
            t.eq(options("browser").map(o => [o.modelData.id, o.selected]), [["firefox.desktop", true], ["zen.desktop", false]]);
        },
        "picking the current app only folds the row": function () {
            t.wait(60);
            t.click(option("browser", "firefox.desktop"));
            t.wait(() => options("browser").length === 0);
            t.wait(100);
            t.eq(t.calls("python3 " + root.script + " set"), []);
        },
        "picking an app saves it and shows what the script says": function () {
            pick("browser", "zen.desktop");
            t.eq(page.openKind, "");
            t.wait(() => !page.saving);
            t.eq(t.calls("python3 " + root.script + " set"), ["python3 " + root.script + " set browser zen.desktop"]);
            t.wait(60);
            t.textItem(row("browser"), "Zen");
            t.eq(page.statusMessage, "");
        },
        "a second pick waits for the first": function () {
            const n = t.calls("python3 " + root.script + " set").length;
            page.choose("browser", "firefox.desktop");
            page.choose("text", "slow.desktop");
            t.wait(() => !page.saving);
            t.eq(t.calls("python3 " + root.script + " set").length, n + 1);
        },
        "a failure says why and keeps what was there": function () {
            const before = JSON.stringify(page.kinds);
            page.choose("text", "fail.desktop");
            t.wait(() => !page.saving);
            t.eq(page.statusMessage, "Error: another file decides this one");
            t.eq(JSON.stringify(page.kinds), before);
        },
        "a list asked for before a change doesn't undo it": function () {
            t.run("touch", t.home + "/default-apps.slow");
            t.wait(200);
            page.refresh();
            page.choose("browser", "zen.desktop");
            t.wait(() => !page.saving);
            t.eq(page.kinds[0].current, "zen.desktop");
            t.wait(() => !page.listing);
            t.eq(page.kinds[0].current, "zen.desktop");
        },
        "coming back reads the list again and folds the row": function () {
            page.openKind = "browser";
            const n = t.calls("python3 " + root.script + " list").length;
            page.visible = false;
            page.visible = true;
            t.eq(page.openKind, "");
            t.wait(() => t.calls("python3 " + root.script + " list").length === n + 1);
        }
    })
}
