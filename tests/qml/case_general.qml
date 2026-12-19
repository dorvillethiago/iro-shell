import QtQuick
import Quickshell
import "components"
import "components/settings"

ShellRoot {
    id: root
    property var themeData: ({})
    FloatingWindow {
        implicitWidth: 1100
        implicitHeight: 1500
        Item {
            id: stage
            anchors.fill: parent
            GeneralPage { id: page; width: 560; height: 1400 }
            VerticalClock { id: clock; x: 700 }
            CalendarPopover { id: calendar; x: 760; y: 300; visible: true }
            NotificationToasts { id: toasts }
            Harness { id: t; cases: root.cases }
        }
    }
    function saves(): int { return t.calls("python3").filter(c => c.includes("/settings.py set") || c.includes("/settings.py reset")).length; }
    function idle(): void { t.wait(() => !UserSettings.saving); }
    function saved(): var { try { return JSON.parse(t.read(".config/dotfiles/settings.json")); } catch (e) { return null; } }
    function runs(program): var { return t.calls("setpriv").filter(c => c.startsWith("setpriv --pdeathsig TERM " + program + " ")).map(c => c.slice(("setpriv --pdeathsig TERM " + program + " ").length)); }
    function ends(program): int { return t.calls("ended --pdeathsig TERM " + program + " ").length; }
    function set(key, value): void { UserSettings.set(key, value); idle(); }
    function section(title): var {
        for (let i = t.textItem(page, title); i; i = i.parent)
            if (i.valueFace !== undefined) return i;
        throw new Error("no section " + title);
    }
    function pick(title, label): void { t.clickText(section(title), label); idle(); }
    function put(field, text): void { field.forceActiveFocus(); field.text = text; }   // keyClick can not type every character
    function area(item): var { return t.find(item, i => t.isType(i, "QQuickMouseArea"))[0]; }
    readonly property string lock: "$HOME/dotfiles/quickshell/.config/quickshell/scripts/lock.sh"
    property var cases: ({
        "nothing runs and nothing is saved by default": function () {
            SystemServices.begin();
            page.refresh();
            t.wait(() => UserSettings.ready);
            t.wait(200);
            t.eq(t.calls("setpriv"), []);
            t.eq(saves(), 0);
            t.textItem(page, "Everything is at its default");
        },
        "locking starts swayidle, before sleep too": function () {
            pick("Lock the screen after", "10 min");
            t.eq(saved().lock_minutes, 10);
            t.wait(() => runs("swayidle").length === 1);
            t.eq(runs("swayidle")[0], "-w timeout 600 " + root.lock + " before-sleep " + root.lock + " --now");
        },
        "turning the screen off is added, with one swayidle at a time": function () {
            pick("Turn the screen off after", "15 min");
            t.wait(() => runs("swayidle").length === 2);
            t.eq(runs("swayidle")[1], "-w timeout 600 " + root.lock + " before-sleep " + root.lock + " --now"
                 + " timeout 900 niri msg action power-off-monitors resume niri msg action power-on-monitors");
            t.eq(ends("swayidle"), 1, "the first one ended");
            pick("Lock the screen after", "Never");
            t.wait(() => runs("swayidle").length === 3);
            t.eq(runs("swayidle")[2], "-w timeout 900 niri msg action power-off-monitors resume niri msg action power-on-monitors");
        },
        "with both at never it ends": function () {
            pick("Turn the screen off after", "Never");
            t.wait(() => ends("swayidle") === 3);
            t.wait(200);
            t.eq(runs("swayidle").length, 3);
            t.eq(page.statusMessage, "");
        },
        "quick changes end with the last one": function () {
            const n = runs("swayidle").length;
            for (const m of [5, 10, 15, 30]) UserSettings.set("lock_minutes", m);
            idle();
            t.wait(() => runs("swayidle").slice(-1)[0].startsWith("-w timeout 1800 "));
            t.wait(300);
            t.eq(runs("swayidle").length - ends("swayidle"), 1, "one runs");
            t.ok(runs("swayidle").length > n);
            t.ok(runs("swayidle").slice(-1)[0].startsWith("-w timeout 1800 "));
        },
        "if it ends by itself it starts again, and says so meanwhile": function () {
            const n = runs("swayidle").length;
            t.run("touch", t.home + "/stop-swayidle");
            t.wait(() => SystemServices.error === "swayidle stopped unexpectedly; trying again");
            t.run("rm", t.home + "/stop-swayidle");
            t.input.wait(5200);
            t.eq(runs("swayidle").length, n + 1);
            t.input.wait(2800);
            t.eq(SystemServices.error, "", "cleared once it runs");
        },
        "a missing program is named, and not retried": function () {
            t.run("sh", "-c", "echo 127 >$HOME/swayidle.code");
            t.wait(() => t.read("swayidle.code") !== "");
            set("lock_minutes", 5);
            t.wait(() => SystemServices.error === "swayidle is missing: install it, then restart the shell");
            const n = runs("swayidle").length;
            t.input.wait(5300);
            t.eq(runs("swayidle").length, n);
            t.run("rm", t.home + "/swayidle.code");
            t.wait(() => t.read("swayidle.code") === "");
            set("lock_minutes", 0);
            t.eq(SystemServices.error, "", "gone once it isn't wanted");
        },
        "night light at night uses the two times": function () {
            pick("Night light", "At night");
            t.eq(saved().night_mode, "scheduled");
            t.wait(() => runs("wlsunset").length === 1);
            t.eq(runs("wlsunset")[0], "-t 4000 -T 6500 -S 07:00 -s 20:00");
            for (const [title, value] of [["From", "20:00"], ["Until", "07:00"], ["Warmth", "4000 K"]]) t.eq(section(title).value, value);
            set("night_start", 1410);
            set("night_end", 270);
            set("night_temp", 3000);
            t.wait(() => runs("wlsunset").slice(-1)[0] === "-t 3000 -T 6500 -S 04:30 -s 23:30");
            t.eq(runs("wlsunset").length - ends("wlsunset"), 1);
        },
        "night light always is warm day and night, without times": function () {
            pick("Night light", "Always");
            t.wait(() => runs("wlsunset").slice(-1)[0] === "-t 3000 -T 3001 -S 04:30 -s 23:30");
            t.eq(t.find(page, i => ["From", "Until"].includes(i.text)).length, 0);
            t.eq(section("Warmth").value, "3000 K");
            pick("Night light", "Off");
            t.wait(() => runs("wlsunset").length === ends("wlsunset"));
            t.eq(t.find(page, i => i.text === "Warmth").length, 0);
        },
        "the night sliders save their own settings": function () {
            pick("Night light", "At night");
            for (const [title, key] of [["From", "night_start"], ["Until", "night_end"], ["Warmth", "night_temp"]]) {
                const slider = t.find(section(title), i => i.snap !== undefined)[0];
                t.input.mouseClick(area(slider), 8, 14);
                idle();
                t.eq(saved()[key], slider.from, key);
            }
            pick("Night light", "Off");
        },
        "the 12-hour clock": function () {
            t.eq([0, 60, 419, 720, 1439].map(m => UserSettings.formatTime(m)), ["00:00", "01:00", "06:59", "12:00", "23:59"]);
            t.eq(clock.half, "");
            pick("Clock", "12-hour");
            t.eq([0, 60, 419, 720, 1439].map(m => UserSettings.formatTime(m)), ["12:00 AM", "1:00 AM", "6:59 AM", "12:00 PM", "11:59 PM"]);
            const h = new Date().getHours();
            t.eq([clock.hh, clock.half], [String(h % 12 || 12).padStart(2, "0"), h < 12 ? "AM" : "PM"], "at once");
            const at = hour => { clock.show(new Date(2026, 0, 5, hour, 7)); return clock.hh + ":" + clock.mm + clock.half; };
            t.eq([0, 1, 11, 12, 13, 23].map(at), ["12:07AM", "01:07AM", "11:07AM", "12:07PM", "01:07PM", "11:07PM"]);
            t.eq([clock.weekday, clock.day], ["MON", "05"]);
            t.textItem(clock, clock.half);
            const old = new Date(Date.now() - 30 * 3600 * 1000);
            t.eq(Notifications.formatRelativeTime(old.getTime()), UserSettings.formatTime(old.getHours() * 60 + old.getMinutes()));
            pick("Clock", "24-hour");
            t.eq([clock.hh, clock.half], [String(new Date().getHours()).padStart(2, "0"), ""]);
            t.eq([0, 1, 12, 13, 23].map(at), ["00:07", "01:07", "12:07", "13:07", "23:07"]);
            t.eq(t.find(clock, i => i.text === "AM" || i.text === "PM").length, 0);
        },
        "the week starts on the chosen day": function () {
            const at = day => calendar.daysModel.findIndex(d => d.isCurrentMonth && d.day === day) % 7;
            for (const [y, m] of [[2026, 1], [2026, 10], [2027, 4]]) {
                calendar.viewYear = y;
                calendar.viewMonth = m;
                calendar.updateDaysModel();
                const weekday = new Date(y, m, 1).getDay();
                t.eq(at(1), (weekday + 6) % 7, "Monday first");
                set("week_start", "sunday");
                t.eq(calendar.weekdayNames[0], "Su");
                t.eq(at(1), weekday, "Sunday first, at once");
                t.eq(calendar.daysModel.length, 42);
                set("week_start", "monday");
                t.eq([calendar.weekdayNames[0], at(1)], ["Mo", (weekday + 6) % 7]);
            }
            pick("First day of the week", "Sunday");
            t.eq(saved().week_start, "sunday");
            const label = n => t.textItem(calendar, n).color;
            t.ok(String(label("Su")) === String(label("Sa")) && String(label("Su")) !== String(label("Mo")), "weekend days stand out");
            pick("First day of the week", "Monday");
        },
        "the screenshot folder saves with Enter or the button": function () {
            const field = () => t.inputs(section("Screenshot folder"))[0];
            const saveButton = () => t.find(section("Screenshot folder"), i => t.isType(i, "SettingsButton"))[0];
            t.textItem(section("Screenshot folder"), "~/Pictures/Screenshots");
            const n = saves();
            field().forceActiveFocus();
            t.input.keyClick(Qt.Key_Return);
            t.clickText(section("Screenshot folder"), "Save");
            t.wait(150);
            t.eq(saves(), n, "nothing to save");
            t.eq(saveButton().enabled, false);
            root.put(field(), "~/Shots");
            t.eq(saves(), n, "not while typing");
            t.eq(saveButton().enabled, true);
            t.input.keyClick(Qt.Key_Return);
            idle();
            t.eq(saved().screenshot_dir, "~/Shots");
            t.ok(t.read(".config/dotfiles/niri.kdl").includes('screenshot-path "~/Shots/'));
            root.put(field(), t.home + "/Other");
            t.clickText(section("Screenshot folder"), "Save");
            idle();
            t.eq(saved().screenshot_dir, "~/Other");
            t.eq(field().text, "~/Other", "shown as it was kept");
        },
        "a folder that can't be used is refused and can be corrected": function () {
            const field = t.inputs(section("Screenshot folder"))[0];
            field.text = "never saved";
            page.refresh();
            t.eq(field.text, "~/Other", "reopening shows what is saved");
            root.put(field, "Shots");
            t.input.keyClick(Qt.Key_Return);
            t.wait(() => page.statusMessage === "Error: That folder can't be used");
            t.wait(() => UserSettings.values.screenshot_dir === "~/Other");
            page.refresh();
            t.eq(field.text, "~/Other");
            field.text = "";
            t.clickText(section("Screenshot folder"), "Save");
            idle();
            t.eq(saved().screenshot_dir, undefined);
        },
        "restoring asks first and stops what was running": function () {
            set("lock_minutes", 30);
            set("night_mode", "always");
            set("mouse_speed", 0.7);
            t.wait(() => runs("swayidle").length > ends("swayidle") && runs("wlsunset").length > ends("wlsunset"));
            t.clickText(page, "Restore defaults");
            t.textItem(page, "Restore every general setting?");
            t.clickText(page, "Restore");
            idle();
            t.eq(saved(), { mouse_speed: 0.7 });
            t.wait(() => runs("wlsunset").length === ends("wlsunset"));
            set("column_width", "third");
            set("lock_minutes", 5);
            t.clickText(page, "Restore defaults");
            page.refresh();
            t.eq(t.find(page, i => i.text === "Cancel").length, 0, "reopening drops the question");
        },
        // Last: its window takes the keyboard focus from the page.
        "notifications stay as long as chosen": function () {
            const shown = (urgency, expire) => {
                toasts.toasts.clear();
                toasts.addToast({ id: 1, urgency: urgency, expireTimeout: expire, summary: "", body: "", appName: "", actions: [] });
                const d = toasts.toasts.get(0).duration;
                toasts.toasts.clear();
                return d;
            };
            t.eq([shown(1, -1), shown(0, -1), shown(2, -1), shown(1, 1234)], [5000, 3500, 0, 1234]);
            t.eq(section("Notifications stay for").value, "5 s");
            set("toast_seconds", 10);
            t.eq([shown(1, -1), shown(0, -1), shown(2, -1), shown(1, 1234)], [10000, 7000, 0, 1234]);
            t.input.mouseClick(area(t.find(section("Notifications stay for"), i => i.snap !== undefined)[0]), 8, 14);
            idle();
            t.eq(saved().toast_seconds, 2);
        },
        "the page shows the error the shell's services report, also one that comes later": function () {
            page.refresh();
            t.wait(200);
            t.eq(page.statusMessage, "");
            t.run("sh", "-c", 'printf "swayidle is missing\\n" >"$HOME/services.error"');
            t.wait(() => t.read("services.error") !== "");
            t.wait(() => page.statusMessage === "Error: swayidle is missing");   // asked again while shown
            t.ok(t.calls("qs ipc").includes("qs ipc call services error"), "asked of the shell, which runs them");
            t.run("rm", t.home + "/services.error");
            t.wait(() => page.statusMessage === "");
        }
    })
}
