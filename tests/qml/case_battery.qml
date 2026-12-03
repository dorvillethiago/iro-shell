import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "components"

ShellRoot {
    id: root
    property var themeData: ({})
    FloatingWindow {
        implicitWidth: 600
        implicitHeight: 400
        Item {
            id: stage
            anchors.fill: parent
            BatteryEdge { id: edge; cutoutX: 64; cutoutY: 14; cutoutW: 520; cutoutH: 360; cornerR: 16; pad: 14 }
            Harness { id: t; cases: root.cases }
        }
    }
    // A battery as UPower reports it; percentage runs from 0 to 1.
    function battery(fraction, state, extra): var {
        return Object.assign({ ready: true, isLaptopBattery: true, isPresent: true, percentage: fraction,
                               state: state, timeToEmpty: 0, timeToFull: 0 }, extra ?? {});
    }
    function number(): var { return t.find(stage, i => i.objectName === "batteryNumber")[0] ?? null; }
    function lit(fraction): bool { return Math.abs(edge.drawn - fraction * edge.length) < 0.5; }
    function same(a, b): bool { return Qt.colorEqual(a, b); }
    property var cases: ({
        "without a battery nothing is drawn": function () {
            BatteryState.device = null;
            t.wait(() => number() === null && edge.drawn === 0);
            BatteryState.device = Object.assign(battery(0.5, UPowerDeviceState.Discharging), { isLaptopBattery: false });
            t.wait(300);
            t.ok(number() === null && edge.drawn === 0, "a mouse or headset battery isn't the computer's");
        },
        "the outline runs along the bottom and round both lower corners": function () {
            t.ok(Math.abs(edge.length - ((520 - 32) + Math.PI * 15.5)) < 0.01, "length " + edge.length);
        },
        "on battery: the number, and a muted line as long as the charge": function () {
            BatteryState.device = battery(0.64, UPowerDeviceState.Discharging, { timeToEmpty: 11400 });
            t.wait(() => number() !== null);
            t.eq(number().text, "64");
            t.wait(() => lit(0.64));
            t.ok(same(number().color, edge.fgColor), "the number is plain");
            t.ok(same(edge.lineColor, Qt.rgba(edge.mutedColor.r, edge.mutedColor.g, edge.mutedColor.b, 0.7)), "the line is muted");
            t.eq(BatteryState.detail, "About 3 h 10 min left");
        },
        "the number sits in the frame's bottom-right corner": function () {
            const n = number();
            t.eq(n.x + n.width, 64 + 520, "right-aligned with the window area");
            t.ok(n.y >= 14 + 360 && n.y + n.height <= 14 + 360 + 14 + 1, "inside the frame below it");
        },
        "charging: a bolt, and the accent color": function () {
            BatteryState.device = battery(0.64, UPowerDeviceState.Charging, { timeToFull: 2400 });
            t.wait(() => number().text === "󱐋 64");
            t.wait(() => same(number().color, edge.accentColor));
            t.ok(same(edge.lineColor, edge.accentColor), "the line too");
            t.eq(BatteryState.detail, "Full in about 40 min");
        },
        "low: the urgent color": function () {
            BatteryState.device = battery(0.12, UPowerDeviceState.Discharging);
            t.wait(() => same(number().color, edge.urgentColor));
            t.ok(same(edge.lineColor, edge.urgentColor), "the line too");
            t.eq(number().text, "12");
            t.wait(() => lit(0.12));
            t.eq(BatteryState.detail, "", "no time known, so no tooltip");
        },
        "full on the charger: quiet again": function () {
            BatteryState.device = battery(1, UPowerDeviceState.FullyCharged);
            t.wait(() => number().text === "100");
            t.wait(() => same(number().color, edge.fgColor));
            t.wait(() => lit(1));
            t.eq(BatteryState.detail, "Fully charged");
        },
        "a battery that goes away takes its line and number with it": function () {
            BatteryState.device = Object.assign(battery(0.5, UPowerDeviceState.Discharging), { isPresent: false });
            t.wait(() => number() === null && edge.drawn === 0);
        },
    })
}
