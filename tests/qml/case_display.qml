import QtQuick
import Quickshell
import "components"

ShellRoot {
    id: root
    property var themeData: ({})
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 1200
        Item {
            id: stage
            anchors.fill: parent
            DisplayPage { id: page; width: 700; height: 1150 }
            Harness { id: t; cases: root.cases }
        }
    }
    function saveWith(reply, code) {
        t.run("sh", "-c", "printf %s '" + reply + "' > $HOME/display.reply; echo " + code + " > $HOME/display.code");
        t.wait(150);
        page.statusMessage = "";
        page.setDraftScale(1.75);
        page.saveChanges();
        t.wait(() => page.statusMessage !== "");
    }
    property var cases: ({
        "lists the monitors": function () {
            t.wait(() => page.displays.length === 2);
            t.eq(page.activeScale, 1.5);
            t.eq(page.hasChanges, false);
        },
        "a scale preset makes a draft, discard drops it": function () {
            t.clickText(page, "200%");
            t.eq(page.activeScale, 2);
            t.eq(page.hasChanges, true);
            page.resetDraft();
            t.eq(page.hasChanges, false);
        },
        "selecting the other monitor shows its settings": function () {
            t.clickText(page, "Other");
            t.eq(page.currentDisplay.name, "B");
            t.clickText(page, "Main");
            t.eq(page.currentDisplay.name, "A");
        },
        "typing a negative offset is accepted": function () {
            const field = t.inputs(page)[0];
            t.type(field, "-42");
            t.input.keyClick(Qt.Key_Return);
            t.eq(page.activeX, -42);
            page.resetDraft();
        },
        "position buttons step and align to the other monitor": function () {
            t.clickText(page, "+50");
            t.eq(page.activeX, 50);
            t.clickText(page, "Center");
            t.eq(page.activeX, 320);
            t.clickText(page, "Below");
            t.eq(page.activeY, 1080);
            t.clickText(page, "Origin");
            t.eq(page.activeX, 0);
            page.resetDraft();
        },
        "dragging the scale slider makes a draft as it moves": function () {
            const slider = t.find(page, i => i.moved !== undefined && i.snap !== undefined)[0];
            const area = t.find(slider, i => t.isType(i, "QQuickMouseArea"))[0], before = page.activeScale;
            t.input.mousePress(area, 8 + (area.width - 16) * 0.2, 14);
            t.input.mouseMove(area, 8 + (area.width - 16) * 0.4, 14);
            t.eq(page.activeScale, 1.5);
            t.input.mouseMove(area, area.width + 50, 14);
            t.eq(page.activeScale, 2.25);
            t.input.mouseRelease(area, area.width + 50, 14);
            t.eq(page.activeScale, 2.25);
            page.setDraftScale(before);
        },
        "the slider buttons step by 5%": function () {
            const plus = t.find(page, i => i.text === "󰐕")[0];
            for (let i = plus; i; i = i.parent) {
                const area = Array.from(i.children).find(c => t.isType(c, "QQuickMouseArea"));
                if (area) { t.click(area); break; }
            }
            t.eq(page.activeScale.toFixed(2), "1.55");
            page.resetDraft();
        },
        "saving sends only what changed": function () {
            root.saveWith('{"success":true}', 0);
            t.eq(t.calls("display apply"), ['display apply {"scales":[{"name":"A","scale":1.75}],"positions":[]}']);
            t.ok(!page.statusMessage.startsWith("Error"), page.statusMessage);
        },
        "a refused change is an error": function () {
            root.saveWith('{"success":false,"error":"A: refused"}', 1);
            t.eq(page.statusMessage, "Error: A: refused");
        },
        "applied but not saved is an error": function () {
            root.saveWith('{"success":true,"warning":"not saved"}', 0);
            t.eq(page.statusMessage, "Error: not saved");
        },
        "an unreadable result is an error": function () {
            root.saveWith('garbage', 0);
            t.ok(page.statusMessage.startsWith("Error"), page.statusMessage);
        },
        "a rate and a size make a draft, and a size keeps the nearest rate": function () {
            page.resetDraft();
            t.clickText(page, "120 Hz");
            t.eq(page.activeMode.mode, "1920x1080@120.000");
            t.eq(page.hasChanges, true);
            t.clickText(page, "1280 × 720");
            t.eq(page.activeMode.mode, "1280x720@120.000");
            page.resetDraft();
            t.clickText(page, "1280 × 720");
            t.eq(page.activeMode.mode, "1280x720@50.000");
            page.resetDraft();
            t.eq(page.hasChanges, false);
        },
        "small sizes show when asked for": function () {
            t.clickText(page, "Show smaller sizes");
            t.wait(400);
            t.clickText(page, "640 × 480");
            t.eq(page.activeMode.mode, "640x480@60.000");
            page.resetDraft();
        },
        "a monitor without modes has no picker": function () {
            page.selectedIndex = 1;
            t.eq(page.activeModes.length, 0);
            t.eq(page.activeMode, null);
            page.selectedIndex = 0;
        },
        "a new mode is tried, and kept when asked": function () {
            t.clickText(page, "120 Hz");
            page.saveChanges();
            t.wait(() => page.trying);
            t.ok(page.keepSeconds > 0);
            t.eq(t.calls("display try"), ['display try {"modes":[{"name":"A","mode":"1920x1080@120.000"}],"scales":[],"positions":[]}']);
            t.clickText(page, "Keep");
            t.wait(() => !page.isApplying);
            t.eq(t.calls("display answer"), ["display answer keep"]);
            t.ok(page.statusMessage.includes("saved"), page.statusMessage);
            t.wait(() => !page.isRefreshing && !page.hasChanges);
        },
        "going back drops the draft": function () {
            t.clickText(page, "120 Hz");
            page.saveChanges();
            t.wait(() => page.trying);
            t.clickText(page, "Go back");
            t.wait(() => !page.isApplying);
            t.eq(t.calls("display answer").slice(-1), ["display answer revert"]);
            t.ok(page.statusMessage.startsWith("Went back"), page.statusMessage);
            t.wait(() => !page.isRefreshing && !page.hasChanges);
        }
    })
}
