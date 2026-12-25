import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    FloatingWindow {
        implicitWidth: 600
        implicitHeight: 500
        Item {
            id: stage
            anchors.fill: parent
            AppImagesPage { id: page; width: 490; height: 410; onStepAside: root.asked.push("aside"); onComeBack: root.asked.push("back") }
            Harness { id: t; cases: root.cases }
        }
    }
    property var asked: []
    function choose(path): void {
        t.run("sh", "-c", 'printf "%s\\n" "$1" >"$HOME/pick.path"', "sh", path);
        t.wait(() => t.read("pick.path").trim() === path);
        root.asked = [];
        t.click(button2("Choose file"));
        t.wait(() => !page.picking);
    }
    function button2(text): var { return t.find(page, i => t.isType(i, "SettingsButton") && i.text === text)[0]; }
    function app(name, more): var {
        return Object.assign({ path: "/a/" + name + ".AppImage", file: name + ".AppImage", title: name, size: 118e6, launcher: true, icon: "" }, more ?? {});
    }
    function write(file, installed, downloads): void {
        const text = JSON.stringify({ folder: t.home + "/Downloads", installed: installed, downloads: downloads });
        t.run("/usr/bin/python3", "-c", "import os,sys; open(sys.argv[1]+'~','w').write(sys.argv[2]); os.replace(sys.argv[1]+'~',sys.argv[1])", t.home + "/" + file, text);
        t.wait(() => t.read(file) === text);
    }
    function list(installed, downloads): void {
        write("appimages.json", installed, downloads);
        page.refresh();
        t.wait(() => !page.listing && page.installed.length === installed.length && page.downloads.length === downloads.length);
        t.wait(50);
    }
    function cards(): var { return t.find(page, i => t.isType(i, "AppImageCard")); }
    function card(name): var { return cards().find(c => c.modelData.title === name); }
    function button(name, text): var { return t.find(card(name), i => t.isType(i, "SettingsButton") && i.text === text)[0]; }
    function trash(name): var { return t.find(card(name), i => t.isType(i, "SettingsButton") && i.icon === "󰆴")[0]; }
    function done(): var { return t.calls("appimage ").filter(c => !c.includes("list --json")); }

    property var cases: ({
        "with none it says how to get one": function () {
            t.run("mkdir", "-p", t.home + "/Downloads");
            t.wait(() => page.read);
            root.list([], []);
            t.textItem(page, "No AppImages yet");
            t.ok(button2("Choose file"), "one can always be chosen");
            t.eq(t.find(page, i => i.text === "In Downloads").length, 0);
        },
        "Downloads come first, with Add; installed ones below": function () {
            root.list([app("Krita"), app("Lost", { launcher: false, size: 2.34e9 })], [app("New")]);
            t.eq(cards().map(c => c.modelData.title), ["New", "Krita", "Lost"]);
            t.textItem(page, "In Downloads");
            t.textItem(card("Krita"), "Krita.AppImage · 118 MB");
            t.textItem(card("Lost"), "Lost.AppImage · 2.3 GB");
            t.eq([!!button("New", "Add"), !!trash("New"), !!button("Krita", "Add to launcher"), !!button("Lost", "Add to launcher")], [true, false, false, true]);
        },
        "a click opens an installed one, never one in Downloads": function () {
            t.click(card("New"));
            t.wait(150);
            t.eq(root.done(), []);
            t.click(card("Krita"));
            t.wait(() => root.done().length === 1);
            t.eq(root.done()[0], "appimage open /a/Krita.AppImage");
        },
        "adding shows it is at work, once, and then it is installed": function () {
            t.run("touch", t.home + "/appimage.wait");
            root.write("appimages.next", [app("Krita"), app("Lost", { launcher: false }), app("New")], []);
            t.click(button("New", "Add"));
            t.wait(() => root.done().length === 2);
            t.eq([page.busy, page.working], [true, "/a/New.AppImage"]);
            t.wait(() => button("New", "Adding…"));
            t.eq([button("New", "Adding…").enabled, trash("Krita").enabled], [false, false], "nothing else meanwhile");
            page.addApp("/a/New.AppImage");
            t.run("rm", t.home + "/appimage.wait");
            t.wait(() => !page.busy && page.downloads.length === 0);
            t.eq(root.done().slice(1), ["appimage install /a/New.AppImage"]);
            t.wait(() => t.find(page, i => i.text === "In Downloads").length === 0, "that part goes when it is empty");
            t.ok(trash("New"));
        },
        "Add to launcher goes once it is there": function () {
            root.write("appimages.next", [app("Krita"), app("Lost"), app("New")], []);
            t.click(button("Lost", "Add to launcher"));
            t.wait(() => !page.busy && !page.listing && page.installed[1].launcher);
            t.wait(() => !button("Lost", "Add to launcher"), "the same card shows what is new about it");
        },
        "deleting asks first": function () {
            const n = root.done().length;
            t.click(trash("Krita"));
            t.textItem(card("Krita"), "Delete this app? Its own settings are kept.");
            t.click(card("Lost"));
            t.wait(100);
            t.eq([page.confirming, root.done().length], ["", n], "a click elsewhere only calls it off");
            t.click(trash("Krita"));
            t.click(button("Krita", "Cancel"));
            t.eq(page.confirming, "");
            t.click(trash("Krita"));
            root.write("appimages.json", [app("Lost"), app("New")], []);
            t.click(button("Krita", "Delete"));
            t.wait(() => !page.busy && page.installed.length === 2);
            t.eq(root.done().slice(n), ["appimage remove /a/Krita.AppImage --yes"]);
        },
        "nothing is cut: the buttons and the question fade one after the other, and a deleted card fades before the others move": function () {
            root.list([app("Krita"), app("Lost"), app("New")], []);
            const krita = card("Krita");
            const all = i => [i].concat(...Array.from(i.children).map(all));
            const actions = all(krita).find(i => i.objectName === "cardActions"), question = all(krita).find(i => i.objectName === "cardQuestion");
            Motion.setSpeed(2);
            try {
                for (const [what, goes, comes] of [["󰆴", actions, question], ["Cancel", question, actions]]) {
                    let most = 0, some = false;
                    t.click(what === "Cancel" ? button("Krita", what) : trash("Krita"));
                    t.wait(() => {
                        most = Math.max(most, Math.min(goes.opacity, comes.opacity));
                        some = some || comes.opacity > 0.05 && comes.opacity < 0.95;
                        return comes.opacity === 1 && goes.opacity === 0;
                    });
                    t.ok(some && most < 0.35, what + ": fades, not over each other: " + most);
                }
                t.click(trash("Krita"));
                t.wait(() => question.opacity === 1);
                root.write("appimages.json", [app("Lost"), app("New")], []);
                let faded = false;
                const lost = card("Lost"), from = lost.y;
                t.click(button("Krita", "Delete"));
                t.wait(() => {
                    if (page.installed.length === 3) {
                        faded = faded || krita.opacity > 0.05 && krita.opacity < 0.95;
                        t.eq(lost.y, from, "the others wait");
                    }
                    return page.installed.length === 2;
                });
                t.ok(faded, "it fades first");
                t.wait(() => card("Lost").y === 0, "then they move up");
            } finally {
                Motion.setSpeed(0);
            }
        },
        "what goes wrong is said": function () {
            root.list([app("Lost")], [app("Taken")]);
            t.click(button("Taken", "Add"));
            t.wait(() => page.statusMessage !== "");
            t.eq(page.statusMessage, "Error: /x/Taken.AppImage already exists: remove it first, or rename the new file");
            t.ok(button("Taken", "Add").enabled, "and it can be tried again");
        },
        "a chosen file is added, from anywhere, with Settings out of the way meanwhile": function () {
            root.list([app("Krita"), app("Lost", { launcher: false })], []);
            const n = root.done().length;
            t.run("touch", t.home + "/pick.wait", t.home + "/appimage.wait");
            t.wait(() => t.read("pick.path") !== null);
            root.asked = [];
            t.run("sh", "-c", 'echo "/else where/New.AppImage" >"$HOME/pick.path"');
            t.click(button2("Choose file"));
            t.wait(200);
            t.eq([root.asked, page.picking, button2("Choose file").enabled], [["aside"], true, false]);
            t.run("rm", t.home + "/pick.wait");
            t.wait(() => page.busy);
            t.eq([root.asked, page.picking], [["aside", "back"], false]);
            t.wait(() => button2("Adding…"), "it has no card yet: the button says so");
            t.run("rm", t.home + "/appimage.wait");
            t.wait(() => !page.busy);
            t.eq(root.done().slice(n), ["appimage install /else where/New.AppImage"]);
            t.ok(t.calls("python3").some(c => c.includes("pick-file.py Choose an AppImage Add " + t.home + "/Downloads AppImages *.AppImage")), "it starts in Downloads");
        },
        "a chosen one that is installed isn't added again, nor what is no AppImage; closing the picker does nothing": function () {
            root.list([app("Krita"), app("Lost", { launcher: false })], []);
            const n = root.done().length;
            choose("/a/Krita.AppImage");
            t.eq([page.statusMessage, root.asked], ["Krita is already installed", ["aside", "back"]]);
            choose("/a/notes.txt");
            t.eq(page.statusMessage, "Error: that file isn't an AppImage");
            page.statusMessage = "";
            choose("");
            t.eq([page.statusMessage, root.asked], ["", ["aside", "back"]]);
            t.run("touch", t.home + "/pick.fail");
            t.wait(100);
            choose("/a/New.AppImage");
            t.eq(page.statusMessage, "Error: couldn't pick a file: no portal");
            t.run("rm", t.home + "/pick.fail");
            t.wait(150);
            t.eq(root.done().length, n);
            choose("/a/Lost.AppImage");      // there, but not in the launcher
            t.wait(() => !page.busy);
            t.eq(root.done().slice(n), ["appimage install /a/Lost.AppImage"]);
        },
        "a download that arrives while the page shows comes by itself": function () {
            root.list([app("Lost")], []);
            t.wait(300);
            root.write("appimages.json", [app("Lost")], [app("Fresh")]);
            t.run("touch", t.home + "/Downloads/Fresh.AppImage");
            t.wait(() => page.downloads.length === 1 && card("Fresh"));
        }
    })
}
