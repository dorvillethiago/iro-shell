import QtQuick
import ".."
import "../pages"

// The keys of Settings. It finds what there is to press by itself, so a page has nothing to do for
// it: every MouseArea with a pointing hand (a Slider's too) and every text field that shows.
//   No ring: Up and Down go through the pages; Right, Tab and Enter go into this one.
//   A ring: the arrows move it (Left and Right change a slider), Left past the first column goes
//   back to the pages, Tab and Shift+Tab go through all in order, Enter and Space press.
//   Ctrl+Tab and Ctrl+Shift+Tab change page from anywhere.
// Escape isn't here: SettingsDialog has it, whatever holds the focus.
Item {
    id: nav

    required property var theme
    // What the keys move in: the page, or what lies over it (then `modal`: the pages wait)
    property Item area: null
    property bool modal: false
    signal pageAsked(int by)

    property rect lastAt: Qt.rect(0, 0, 0, 0)    // where it was, to stay near when its control goes
    onAreaChanged: leave()

    function leave(): void {
        soon.stop();
        KeyStop.shown = false;
        KeyStop.target = null;
        // A field in what opens may just have taken the keys: it keeps them
        const field = nav.Window.activeFocusItem;
        if (!(field instanceof TextInput && field.enabled && inArea(field))) forceActiveFocus();
    }
    function inArea(item: Item): bool {
        for (let i = item; i; i = i.parent)
            if (i === area) return true;
        return false;
    }
    function boxOf(item: Item): Item { return item instanceof TextInput ? item : item.parent; }
    function place(item: Item): rect {
        const box = boxOf(item);
        return box.mapToItem(nav, 0, 0, box.width, box.height);
    }

    function stops(): var {
        const out = [];
        const walk = item => {
            if (!item.visible || !item.enabled || item.opacity < 0.01) return;
            if (item instanceof TextInput) {
                if (!item.readOnly) out.push(item);
                return;
            }
            if (item instanceof MouseArea && item.cursorShape === Qt.PointingHandCursor && item.width > 0 && item.height > 0) out.push(item);
            for (const child of item.children) walk(child);
        };
        if (area) walk(area);
        return out;
    }

    // The nearest one past this one's edge, those in line with it first
    function toward(all: var, from: rect, dx: int, dy: int): Item {
        let best = null, least = Infinity;
        for (const item of all) {
            const r = place(item);
            const ahead = dx > 0 ? r.x - from.right : dx < 0 ? from.x - r.right : dy > 0 ? r.y - from.bottom : from.y - r.bottom;
            if (ahead < -2) continue;
            const aside = dx !== 0 ? Math.max(0, r.y - from.bottom, from.y - r.bottom) : Math.max(0, r.x - from.right, from.x - r.right);
            if (dx !== 0 && aside > 0) continue;     // sideways stays in its row
            const off = dx !== 0 ? Math.abs(r.y + r.height / 2 - from.y - from.height / 2) : Math.abs(r.x - from.x);
            const cost = ahead + (aside + off) * 0.1;
            if (cost < least) {
                least = cost;
                best = item;
            }
        }
        return best;
    }
    function nearest(all: var): Item {
        let best = null, least = Infinity;
        for (const item of all) {
            const r = place(item), far = Math.abs(r.y - lastAt.y) * 4 + Math.abs(r.x - lastAt.x);
            if (far < least) {
                least = far;
                best = item;
            }
        }
        return best;
    }

    // Into the page. One still coming (right after Up or Down) has nothing to press yet: as it does
    function goIn(last: bool): void {
        const all = stops();
        soon.last = last;
        if (all.length > 0) go(all[last ? all.length - 1 : 0]);
        else if (!soon.running) {
            soon.tries = 15;
            soon.start();
        }
    }
    Timer {
        id: soon
        property int tries: 0
        property bool last: false
        interval: 40
        repeat: true
        onTriggered: {
            if (--tries <= 0 || nav.stops().length > 0) stop();
            if (!running && tries > 0) nav.goIn(last);
        }
    }

    function go(item: Item): void {
        if (!item) return;
        soon.stop();
        KeyStop.target = item;
        KeyStop.shown = true;
        if (item instanceof TextInput) item.forceActiveFocus();
        else forceActiveFocus();
        lastAt = place(item);
        reveal(boxOf(item));
    }
    // Scrolls the list it is in until it shows whole, clear of the faded edge
    function reveal(box: Item): void {
        for (let i = box.parent; i && i !== nav; i = i.parent) {
            const view = i as Flickable;
            if (!view || view.contentHeight <= view.height) continue;
            const y = box.mapToItem(view, 0, 0).y, room = 32;
            const by = y < room ? y - room : Math.max(0, Math.min(y - room, y + box.height + room - view.height));
            const first = view.originY - view.topMargin, last = view.originY + view.contentHeight + view.bottomMargin - view.height;
            const to = Math.max(first, Math.min(last, view.contentY + by));
            scroll.stop();
            if (Motion.speedFactor === 0) {
                view.contentY = to;
            } else {
                scroll.target = view;
                scroll.to = to;
                scroll.start();
            }
            return;
        }
    }
    NumberAnimation { id: scroll; property: "contentY"; duration: Motion.durFast; easing.type: Motion.easeStandard }

    Keys.onPressed: event => {
        const key = event.key, ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        const tab = key === Qt.Key_Tab || key === Qt.Key_Backtab;
        const back = key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) !== 0;
        const dx = key === Qt.Key_Right ? 1 : key === Qt.Key_Left ? -1 : 0;
        const dy = key === Qt.Key_Down ? 1 : key === Qt.Key_Up ? -1 : 0;
        const enter = key === Qt.Key_Return || key === Qt.Key_Enter;
        if (!tab && !dx && !dy && !enter && key !== Qt.Key_Space) return;
        if ((event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) !== 0 || (ctrl && !tab)) return;
        event.accepted = true;
        if (ctrl) {
            if (!modal) pageAsked(back ? -1 : 1);
            return;
        }

        const all = stops();
        // A field clicked into counts as where the keys are
        const field = all.find(i => i instanceof TextInput && i.activeFocus) ?? null;
        const at = field ?? (all.includes(KeyStop.target) ? KeyStop.target : null);
        if (at !== null) lastAt = place(at);
        if (at === null && !KeyStop.shown) {
            if (dy !== 0 && !modal) pageAsked(dy);
            else if (dx >= 0 && !event.isAutoRepeat) goIn(tab && back);
        } else if (at === null || (field === null && !KeyStop.shown)) {
            // Its control has gone (a menu closed, a card removed), or the pointer hid the ring
            go(at ?? nearest(all));
        } else if (tab) {
            go(all[(all.indexOf(at) + (back ? -1 : 1) + all.length) % all.length]);
        } else if (dx !== 0 && at.parent instanceof Slider) {
            (at.parent as Slider).nudge(dx);
        } else if (dx !== 0 || dy !== 0) {
            const next = toward(all, place(at), dx, dy);
            if (next) go(next);
            else if (dx < 0 && !modal) leave();
        } else if (field === null && !event.isAutoRepeat && !(at.parent instanceof Slider)) {
            (at as MouseArea).clicked(null);
        }
    }

    // The pointer takes over once it really moves
    HoverHandler {
        property point last: Qt.point(-1, -1)
        onPointChanged: {
            const p = point.scenePosition;
            if (last.x >= 0 && Math.abs(p.x - last.x) + Math.abs(p.y - last.y) > 4) KeyStop.shown = false;
            last = Qt.point(p.x, p.y);
        }
    }

    // In the control itself, so it scrolls and is clipped with it. A field outlines itself.
    KeyRing {
        id: ring
        readonly property Item on: KeyStop.target && !(KeyStop.target instanceof TextInput) ? KeyStop.target.parent : null
        // Going, it fades where it was. With no control to be on (its last one may be gone too) it never
        // shows: its parent is then all of Settings' window, the whole screen
        property Item last: null
        onOnChanged: if (on !== null) last = on
        parent: last ?? nav
        visible: opacity > 0.01 && last !== null
        z: 10
        shown: KeyStop.shown && on !== null
        around: 0
        // The control's own corners: a Rectangle's, or the `radius` another item states. Else a button's
        readonly property var shape: last
        readonly property int themeRadius: nav.theme.border_radius ?? 16
        radius: shape?.radius ?? (themeRadius === 0 ? 0 : Math.min(8, Math.round(themeRadius * 0.5)))
        ringColor: nav.theme.foreground ?? Defaults.foreground   // the accent is what's chosen
    }
}
