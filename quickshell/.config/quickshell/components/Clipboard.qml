pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What was copied, newest first, with the pinned ones before it. scripts/clipboard.py keeps it and
// says where; `wl-paste --watch` runs that on every copy, and each run prints the whole history.
// shell.qml starts this.
Singleton {
    id: clipboard

    property var entries: []
    readonly property var byId: entries.reduce((all, e) => { all[e.id] = e; return all; }, {})
    readonly property int loose: entries.filter(e => !e.pinned).length      // what Clear would take
    readonly property string error: watcher.error
    readonly property string script: Quickshell.shellPath("scripts/clipboard.py")

    function begin(): void {
        watcher.wanted = true;
    }
    function read(line: string): void {
        try {
            entries = JSON.parse(line);
        } catch (e) {
            console.warn("Clipboard: not a history:", line.slice(0, 80));
        }
    }

    // The ids of those that have every word of the query, in the same order
    function search(query: string): var {
        const words = query.toLowerCase().split(/\s+/).filter(w => w !== "");
        return entries.filter(e => {
            const text = (e.title + "\n" + e.about + "\n" + e.text).toLowerCase();
            return words.every(w => text.includes(w));
        }).map(e => e.id);
    }

    function copy(id: string): void { ask(["copy", id]); }
    function pin(id: string, on: bool): void { ask([on ? "pin" : "unpin", id]); }
    function remove(id: string): void { ask(["delete", id]); }
    function clear(): void { ask(["clear"]); }

    // One after the other
    property var asked: []
    property bool busy: false
    function ask(what: var): void {
        asked.push(what);
        next();
    }
    function next(): void {
        if (busy || asked.length === 0)
            return;
        busy = true;
        asking.command = ["python3", script].concat(asked.shift());
        asking.running = true;
    }
    Process {
        id: asking
        stdout: SplitParser { onRead: line => clipboard.read(line) }
        onExited: {
            clipboard.busy = false;
            Qt.callLater(clipboard.next);
        }
    }

    Service {
        id: watcher
        program: "wl-paste"
        args: ["--watch", "python3", clipboard.script, "store"]
        onSaid: line => clipboard.read(line)
    }
}
