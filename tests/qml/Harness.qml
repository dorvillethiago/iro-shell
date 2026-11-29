import QtQuick
import QtTest
import Quickshell

// Runs test cases inside a QuickShell process. Each case is a generator function:
//   yield () => condition   waits until it is true (and fails after 4 seconds)
//   yield 200               waits that many milliseconds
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

    property var _names: []
    property var _gen: null
    property var _cond: null
    property double _until: 0
    property int _waits: 0

    // error is null when the case passed; a failure with an empty message is still a failure.
    function _finish(error): void {
        const name = _names.shift();
        console.warn(error === null ? "@@PASS " + name : "@@FAIL " + name + " :: " + (error || "check failed"));
        _gen = null;
        _cond = null;
    }
    function _tick(): void {
        if (!_gen) {
            if (_names.length === 0) {
                ticker.stop();
                console.warn("@@DONE");
                return;
            }
            _gen = cases[_names[0]]();
            _until = 0;
            _waits = 0;
        }
        try {
            if (_cond && !_cond()) {
                if (Date.now() > _until) throw new Error("timed out at wait " + _waits + " of this case");
                return;
            }
            if (!_cond && Date.now() < _until) return;
            const step = _gen.next();
            if (step.done) { _finish(null); return; }
            _waits++;
            _cond = typeof step.value === "function" ? step.value : null;
            _until = Date.now() + (_cond ? 4000 : Number(step.value ?? 0));
        } catch (e) {
            _finish(String(e.message ?? e));
        }
    }
    Timer { id: ticker; interval: 20; repeat: true; onTriggered: harness._tick() }
    Timer {
        interval: 600
        running: true
        onTriggered: { harness._names = Object.keys(harness.cases); ticker.start(); }
    }
}
