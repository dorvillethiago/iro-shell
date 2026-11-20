import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    // Reactive Theme Connection (reloads on ~/.cache/theme/theme.json changes)
    FileView {
        id: themeFile
        path: Quickshell.env("HOME") + "/.cache/theme/theme.json"
        watchChanges: true
        blockLoading: true
        onFileChanged: {
            themeFile.reload();
            Quickshell.reload();
        }
    }

    // Direct IPC endpoint for external scripts (e.g. apply.py)
    IpcHandler {
        target: "theme"

        function reload(): void {
            themeFile.reload();
            Quickshell.reload();
        }
    }

    Component.onCompleted: {
        Quickshell.watchFiles = true;
    }

    FontLoader {
        id: cjkFont
        source: "file:///usr/share/fonts/google-noto-sans-cjk-vf-fonts/NotoSansCJK-VF.ttc"
    }

    readonly property var themeData: {
        try {
            return JSON.parse(themeFile.text());
        } catch (e) {
            return {
                "container_radius": 16,
                "window_radius": 16,
                "outer_padding": 14,
                "sidebar_width": 50,
                "chassis_opacity": 0.92,
                "background": "#111111",
                "border": "#2a2a2a",
                "accent": "#e0e0e0"
            };
        }
    }

    // 0. Transparent Spacers: Reserve layer-shell exclusive zones so tiled and maximized windows respect the container
    Variants {
        model: Quickshell.screens

        Scope {
            required property var modelData

            component Spacer: PanelWindow {
                screen: modelData
                color: "transparent"
                WlrLayershell.layer: WlrLayer.Bottom
                WlrLayershell.namespace: "frame-spacer"
            }

            Spacer {
                anchors { left: true; top: true; bottom: true }
                implicitWidth: (root.themeData.sidebar_width ?? 50) + (root.themeData.outer_padding ?? 14)
                exclusiveZone: implicitWidth
            }
            Spacer {
                anchors { right: true; top: true; bottom: true }
                implicitWidth: root.themeData.outer_padding ?? 14
                exclusiveZone: implicitWidth
            }
            Spacer {
                anchors { top: true; left: true; right: true }
                implicitHeight: root.themeData.outer_padding ?? 14
                exclusiveZone: implicitHeight
            }
            Spacer {
                anchors { bottom: true; left: true; right: true }
                implicitHeight: root.themeData.outer_padding ?? 14
                exclusiveZone: implicitHeight
            }
        }
    }

    // Visual Desktop Frame & Sidebar
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win

            property var modelData
            screen: modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "shell-chassis"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // Geometry constants dynamically derived from theme engine
            readonly property int pad: root.themeData.outer_padding ?? 14
            readonly property int sideWidth: root.themeData.sidebar_width ?? 50
            readonly property int cutoutX: sideWidth + pad // 78px
            readonly property int cutoutY: pad             // 14px
            readonly property int cutoutW: Math.max(100, width - cutoutX - pad)
            readonly property int cutoutH: Math.max(100, height - pad * 2)
            readonly property int cornerR: root.themeData.container_radius ?? 16
            readonly property real chassisOpacity: root.themeData.chassis_opacity ?? 0.92
            readonly property color chassisBg: {
                let base = Qt.color(root.themeData.background ?? "#111111");
                return Qt.rgba(base.r, base.g, base.b, chassisOpacity);
            }

            // 1. The Solid Chassis (#111111) with the Hollow Desktop Cutout
            Shape {
                id: chassis
                anchors.fill: parent

                ShapePath {
                    fillColor: win.chassisBg
                    strokeColor: "transparent"
                    fillRule: ShapePath.OddEvenFill

                    // Outer screen rect (clockwise)
                    startX: 0; startY: 0
                    PathLine { x: win.width; y: 0 }
                    PathLine { x: win.width; y: win.height }
                    PathLine { x: 0; y: win.height }
                    PathLine { x: 0; y: 0 }

                    // Inner desktop cutout (counter-clockwise with R=20 rounded corners)
                    PathMove { x: win.cutoutX + win.cornerR; y: win.cutoutY }
                    PathLine { x: win.cutoutX + win.cutoutW - win.cornerR; y: win.cutoutY }
                    PathArc {
                        x: win.cutoutX + win.cutoutW
                        y: win.cutoutY + win.cornerR
                        radiusX: win.cornerR; radiusY: win.cornerR
                        direction: PathArc.Clockwise
                    }
                    PathLine { x: win.cutoutX + win.cutoutW; y: win.cutoutY + win.cutoutH - win.cornerR }
                    PathArc {
                        x: win.cutoutX + win.cutoutW - win.cornerR
                        y: win.cutoutY + win.cutoutH
                        radiusX: win.cornerR; radiusY: win.cornerR
                        direction: PathArc.Clockwise
                    }
                    PathLine { x: win.cutoutX + win.cornerR; y: win.cutoutY + win.cutoutH }
                    PathArc {
                        x: win.cutoutX
                        y: win.cutoutY + win.cutoutH - win.cornerR
                        radiusX: win.cornerR; radiusY: win.cornerR
                        direction: PathArc.Clockwise
                    }
                    PathLine { x: win.cutoutX; y: win.cutoutY + win.cornerR }
                    PathArc {
                        x: win.cutoutX + win.cornerR
                        y: win.cutoutY
                        radiusX: win.cornerR; radiusY: win.cornerR
                        direction: PathArc.Clockwise
                    }
                }
            }

            // 2. Subtle 1px Desktop Container Border
            Rectangle {
                x: win.cutoutX
                y: win.cutoutY
                width: win.cutoutW
                height: win.cutoutH
                radius: win.cornerR
                color: "transparent"
                border.color: root.themeData.border ?? "#2a2a2a"
                border.width: 1
            }

            // 3. Input Mask: Hollow Center lets mouse clicks pass directly into windows & desktop
            Rectangle {
                id: maskCutout
                x: win.cutoutX
                y: win.cutoutY
                width: win.cutoutW
                height: win.cutoutH
                radius: win.cornerR
                visible: false
            }

            Rectangle {
                id: maskRoot
                anchors.fill: parent
                visible: false
            }

            mask: Region {
                item: maskRoot
                Region {
                    item: maskCutout
                    intersection: Intersection.Subtract
                }
            }

            BackgroundEffect.blurRegion: Region {
                item: maskRoot
                Region {
                    item: maskCutout
                    intersection: Intersection.Subtract
                }
            }

            // 4. The Left Sidebar (sits directly on the solid #111111 background)
            Item {
                id: sidebar
                x: 0
                y: 0
                width: win.cutoutX
                height: win.height

                // Top: Kanji 道 (michi — The Way / Path)
                Item {
                    id: topSection
                    width: parent.width
                    height: win.pad * 2
                    anchors.top: parent.top
                    anchors.topMargin: win.cornerR

                    Text {
                        id: kanjiText
                        anchors.centerIn: parent
                        text: "道"
                        color: kanjiMouse.containsMouse ? (root.themeData.foreground ?? "#e0e0e0") : (root.themeData.accent ?? "#e0e0e0")
                        font.family: cjkFont.name
                        font.pixelSize: 22
                        font.weight: Font.Black

                        Behavior on color {
                            ColorAnimation { duration: 150 }
                        }
                    }

                    MouseArea {
                        id: kanjiMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            launcherProc.running = false;
                            launcherProc.running = true;
                        }
                    }
                }

                // Middle: Dynamic Workspaces with smooth pill morph animation
                Item {
                    id: middleSection
                    width: parent.width
                    anchors.top: topSection.bottom
                    anchors.bottom: bottomSection.top
                    anchors.margins: 12

                    ListModel {
                        id: wsModel
                    }

                    // Connect to Niri event-stream for dynamic workspace tracking
                    Process {
                        id: wsStream
                        command: ["niri", "msg", "--json", "event-stream"]
                        running: true
                        stdout: SplitParser {
                            onRead: data => {
                                try {
                                    let evt = JSON.parse(data);
                                    if (evt.WorkspacesChanged) {
                                        let allWs = evt.WorkspacesChanged.workspaces;
                                        let myWs = allWs.filter(w => w.output === win.screen.name);
                                        myWs.sort((a, b) => a.idx - b.idx);

                                        let match = (wsModel.count === myWs.length);
                                        if (match) {
                                            for (let i = 0; i < myWs.length; i++) {
                                                if (wsModel.get(i).wsId !== myWs[i].id) {
                                                    match = false;
                                                    break;
                                                }
                                            }
                                        }

                                        if (!match) {
                                            wsModel.clear();
                                            for (let i = 0; i < myWs.length; i++) {
                                                wsModel.append({
                                                    wsId: myWs[i].id,
                                                    wsIdx: myWs[i].idx,
                                                    isActive: myWs[i].is_active,
                                                    isUrgent: myWs[i].is_urgent || false
                                                });
                                            }
                                        } else {
                                            for (let i = 0; i < myWs.length; i++) {
                                                wsModel.setProperty(i, "isActive", myWs[i].is_active);
                                                wsModel.setProperty(i, "isUrgent", myWs[i].is_urgent || false);
                                            }
                                        }
                                    } else if (evt.WorkspaceActivated) {
                                        let actId = evt.WorkspaceActivated.id;
                                        let isMine = false;
                                        for (let i = 0; i < wsModel.count; i++) {
                                            if (wsModel.get(i).wsId === actId) {
                                                isMine = true;
                                                break;
                                            }
                                        }
                                        if (isMine) {
                                            for (let i = 0; i < wsModel.count; i++) {
                                                let active = (wsModel.get(i).wsId === actId);
                                                wsModel.setProperty(i, "isActive", active);
                                            }
                                        }
                                    } else if (evt.WorkspaceUrgencyChanged) {
                                        let urgId = evt.WorkspaceUrgencyChanged.id;
                                        let urgent = evt.WorkspaceUrgencyChanged.urgent;
                                        for (let i = 0; i < wsModel.count; i++) {
                                            if (wsModel.get(i).wsId === urgId) {
                                                wsModel.setProperty(i, "isUrgent", urgent);
                                                break;
                                            }
                                        }
                                    }
                                } catch (e) {}
                            }
                        }
                    }

                    Process {
                        id: wsSwitcher
                        property string targetWs: "1"
                        property string targetScreen: win.screen.name
                        command: ["sh", "-c", "niri msg action focus-monitor " + targetScreen + " && niri msg action focus-workspace " + targetWs]
                    }

                    Process {
                        id: launcherProc
                        command: ["fuzzel"]
                    }

                    Process {
                        id: poweroffProc
                        command: ["systemctl", "poweroff"]
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 10

                        Repeater {
                            model: wsModel

                            Item {
                                required property int wsId
                                required property int wsIdx
                                required property bool isActive
                                required property bool isUrgent

                                width: 28
                                height: pill.height
                                anchors.horizontalCenter: parent.horizontalCenter

                                Rectangle {
                                    id: pill
                                    width: 9
                                    height: isActive ? 28 : 10
                                    radius: 5
                                    anchors.centerIn: parent
                                    color: isUrgent ? (root.themeData.urgent ?? "#e06c75") : (isActive ? (root.themeData.accent ?? "#e0e0e0") : (wsMouseArea.containsMouse ? (root.themeData.foreground_muted ?? "#777777") : "#383838"))

                                    Behavior on height {
                                        NumberAnimation {
                                            duration: 220
                                            easing.type: Easing.OutCubic
                                        }
                                    }

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: 180
                                        }
                                    }
                                }

                                MouseArea {
                                    id: wsMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        wsSwitcher.targetWs = String(wsIdx);
                                        wsSwitcher.targetScreen = win.screen.name;
                                        wsSwitcher.running = false;
                                        wsSwitcher.running = true;
                                    }
                                }
                            }
                        }
                    }
                }

                // Bottom: Vertical Clock & Power Icon
                Column {
                    id: bottomSection
                    width: parent.width
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: win.cornerR
                    spacing: 14

                    // Vertical Clock (HH over MM)
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 2

                        property string hh: "00"
                        property string mm: "00"

                        Timer {
                            interval: 1000
                            running: true
                            repeat: true
                            triggeredOnStart: true
                            onTriggered: {
                                let d = new Date();
                                parent.hh = Qt.formatDateTime(d, "hh");
                                parent.mm = Qt.formatDateTime(d, "mm");
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: parent.hh
                            color: root.themeData.foreground ?? "#e0e0e0"
                            font.pixelSize: 14
                            font.bold: true
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: parent.mm
                            color: root.themeData.foreground_muted ?? "#777777"
                            font.pixelSize: 14
                            font.bold: true
                        }
                    }

                    // Subtle divider
                    Rectangle {
                        width: 20
                        height: 1
                        color: root.themeData.border ?? "#2a2a2a"
                        anchors.horizontalCenter: parent.horizontalCenter
                    }

                    // Power Button
                    Item {
                        width: win.pad * 2
                        height: win.pad * 2
                        anchors.horizontalCenter: parent.horizontalCenter

                        Text {
                            anchors.centerIn: parent
                            text: "⏻"
                            color: powerMouse.containsMouse ? (root.themeData.urgent ?? "#e06c75") : (root.themeData.foreground_muted ?? "#888888")
                            font.pixelSize: 29

                            Behavior on color {
                                ColorAnimation { duration: 150 }
                            }
                        }

                        MouseArea {
                            id: powerMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                poweroffProc.running = false;
                                poweroffProc.running = true;
                            }
                        }
                    }
                }
            }
        }
    }
}
