import QtQuick
import QtTest
import Quickshell

// Runs test cases inside a QuickShell process. Each case is a function; the shell keeps
// running while it waits:
//   t.wait(() => condition)   waits until it is true (and fails after 4 seconds)
//   t.wait(() => condition, note)   the same; the note, a text or a function giving one, goes with the failure
//   t.wait(200)               waits that many milliseconds
// Don't use generators here: in Qt 6.11 their local variables can be lost when garbage is
// collected between steps, which crashes or gives nonsense errors.
Item {
    id: harness

    property var cases: ({})
    readonly property string home: Quickshell.env("HOME")
    property TestCase input: TestCase { name: "input"; when: false }

    function eq(got, want, what): void {
        const a = JSON.stringify(got), b = JSON.stringify(want);
        if (a !== b) throw new Error((what ? what + ": " : "") + "expected " + b + ", got " + a);
    }
    function ok(value, what): void {
        if (!value) throw new Error(what ?? "expected something true");
    }
    function read(name): string {
        const r = new XMLHttpRequest();
        r.open("GET", "file://" + home + "/" + name + "?" + Math.random(), false);
        try { r.send(); } catch (e) { return ""; }
        return r.responseText ?? "";
    }
    // Commands the stubs were run with, optionally only those starting with `prefix`.
    function calls(prefix): var {
        return read("calls.log").split("\n").filter(l => l !== "" && l.startsWith(prefix ?? ""));
    }
    function run(...command): void { Quickshell.execDetached(command); }

    function find(item, pred): var {
        const out = [];
        const walk = i => {
            if (!i.visible) return;
            if (pred(i)) out.push(i);
            for (const c of i.children) walk(c);
        };
        walk(item);
        return out;
    }
    function isType(item, type): bool { return String(item).startsWith(type); }
    function textItem(root, text): var {
        const found = find(root, i => i.text === text && !isType(i, "QQuickTextInput"));
        if (found.length === 0) throw new Error("no visible text '" + text + "'");
        return found[0];
    }
    // Clicks the innermost MouseArea around the element showing `text`.
    function clickText(root, text): void {
        for (let i = textItem(root, text); i; i = i.parent) {
            const area = Array.from(i.children).find(c => isType(c, "QQuickMouseArea"));
            if (area) { click(area); return; }
        }
        throw new Error("nothing clickable around '" + text + "'");
    }
    function click(area): void { input.mouseClick(area, area.width / 2, area.height / 2); }
    function inputs(root): var { return find(root, i => isType(i, "QQuickTextInput")); }
    function type(field, text): void {
        click(field);
        field.selectAll();
        for (const ch of text) input.keyClick(ch);
    }

    property int _waits: 0

    function wait(what, note): void {
        _waits++;
        if (typeof what !== "function") { input.wait(what); return; }
        const until = Date.now() + 4000;
        while (!what()) {
            if (Date.now() > until) throw new Error("timed out at wait " + _waits + " of this case" + (note ? " (" + (typeof note === "function" ? note() : note) + ")" : ""));
            input.wait(20);
        }
    }
    function _runAll(): void {
        for (const name of Object.keys(cases)) {
            _waits = 0;
            let error = null;   // a failure with an empty message is still a failure
            try { cases[name](); } catch (e) { error = String(e.message ?? e); }
            console.warn(error === null ? "@@PASS " + name : "@@FAIL " + name + " :: " + (error || "check failed"));
            input.wait(20);
        }
        console.warn("@@DONE");
    }
    Timer { interval: 600; running: true; onTriggered: harness._runAll() }
}
