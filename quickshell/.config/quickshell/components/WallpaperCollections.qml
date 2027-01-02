import QtQuick
import Quickshell
import Quickshell.Io

// The wallpaper collections: names, each with the pictures in it by their name in ~/Wallpapers,
// the last one added first. A change shows at once and the file follows. A picture whose file is
// gone stays in the file, so it is back where it was when its file is. One of them may rotate
// (WallpaperRotation changes the wallpaper to its pictures). It draws nothing.
Item {
    id: store
    visible: false

    readonly property string path: Quickshell.env("HOME") + "/.config/dotfiles/wallpaper-collections.json"
    property var list: []                 // [{ name, pictures }]
    property var rotates: null            // the one that rotates, by name; "" for all wallpapers, null for none
    readonly property bool busy: saving   // still being written
    readonly property int longest: 40     // a name

    function fileName(path: string): string { return path.split("/").pop(); }
    function find(name: string): var {
        const low = name.trim().toLowerCase();
        return list.find(c => c.name.toLowerCase() === low) ?? null;
    }
    function has(name: string, path: string): bool {
        return find(name)?.pictures.includes(fileName(path)) ?? false;
    }
    function holds(path: string): bool {
        const file = fileName(path);
        return list.some(c => c.pictures.includes(file));
    }

    function toggle(name: string, path: string): void {
        const c = find(name), file = fileName(path);
        if (!c || file === "") return;
        put(list.map(o => o !== c ? o : { name: o.name, pictures: o.pictures.includes(file) ? o.pictures.filter(p => p !== file) : [file].concat(o.pictures) }));
    }
    // A new one with this picture in it, last in the list. A name that is taken: the picture goes in that one.
    function create(name: string, path: string): bool {
        const words = name.trim().slice(0, longest), file = fileName(path);
        if (words === "" || file === "") return false;
        if (find(words)) {
            if (!has(words, path)) toggle(words, path);
        } else {
            put(list.concat([{ name: words, pictures: [file] }]));
        }
        return true;
    }
    // False when the name is another one's
    function rename(name: string, to: string): bool {
        const c = find(name), words = to.trim().slice(0, longest), other = find(words);
        if (!c || words === "" || (other && other !== c)) return false;
        const turns = rotates === c.name;
        if (words !== c.name) put(list.map(o => o === c ? { name: words, pictures: o.pictures } : o), turns ? words : rotates);
        return true;
    }
    function remove(name: string): void {
        const c = find(name);
        if (c) put(list.filter(o => o !== c), rotates === c.name ? null : rotates);
    }
    // One at a time; the same again turns it off
    function rotate(name: var): void {
        tell = true;
        put(list, rotates === name ? null : name);
    }
    // Out of every one: the picture went to the trash
    function forget(path: string): void {
        const file = fileName(path);
        if (holds(path)) put(list.map(o => ({ name: o.name, pictures: o.pictures.filter(p => p !== file) })));
    }

    // For one that isn't watched yet: made by another process since
    function reload(): void { file.reload(); }

    function read(text: string): var {
        const all = JSON.parse(text).collections;
        if (!Array.isArray(all)) throw new Error("no collections");
        return all.filter(c => c && typeof c.name === "string" && c.name.trim() !== "" && Array.isArray(c.pictures))
            .map(c => ({ name: c.name, pictures: c.pictures.filter(p => typeof p === "string") }));
    }

    property bool unreadable: false   // the file is there and makes no sense: kept beside the next one saved
    FileView {
        id: file
        path: store.path
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            if (store.saving) return;   // ours, and older than what is shown
            try {
                store.list = store.read(text());
                const turns = JSON.parse(text()).rotates;
                store.rotates = turns === "" || (typeof turns === "string" && store.find(turns)) ? turns : null;
                store.unreadable = false;
            } catch (e) {
                store.list = [];
                store.rotates = null;
                store.unreadable = true;
            }
        }
        onLoadFailed: store.fromFavorites()
    }
    Component.onCompleted: file.waitForJob()   // read before anyone asks: Settings comes back to an opened one

    // No collections yet: the stars from before there were any are the first one. Their own file
    // is only read, and stays.
    FileView {
        id: stars
        path: Quickshell.env("HOME") + "/.config/dotfiles/wallpaper-favorites.json"
        blockLoading: true
        printErrors: false
    }
    function fromFavorites(): void {
        rotates = null;
        try {
            const names = JSON.parse(stars.text()).favorites.filter(n => typeof n === "string");
            list = names.length > 0 ? [{ name: "Favorites", pictures: names }] : [];
        } catch (e) {
            list = [];
        }
    }

    // Written beside it and moved over it, one at a time.
    property bool saving: false   // our own flag: Process.running turns true late
    property bool dirty: false
    property bool tell: false     // the shell changes the wallpaper, and doesn't watch a file that wasn't there
    function put(next: var, turns: var): void {
        list = next;
        if (turns !== undefined) rotates = turns;
        if (saving) dirty = true;
        else save();
    }
    function save(): void {
        saving = true;
        saver.command = ["sh", "-c", 'mkdir -p "$(dirname "$1")" || exit 1; [ -z "$3" ] || cp -- "$1" "$1.unreadable"; printf "%s\\n" "$2" >"$1.new" && mv "$1.new" "$1"',
                         "sh", path, JSON.stringify({ collections: list, rotates: rotates }, null, 2), unreadable ? "keep" : ""];
        unreadable = false;
        saver.running = true;
    }
    Process {
        id: saver
        onExited: {
            store.saving = false;
            if (store.dirty) {
                store.dirty = false;
                store.save();
            } else {
                file.reload();   // the first save made the file: it is watched from here
                if (store.tell) Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "rotation"]);
                store.tell = false;
                if (UserSettings.values.wallpaper_folder) Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "share"]);
            }
        }
    }
}
