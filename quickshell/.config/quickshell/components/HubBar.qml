pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import "."
import "hub"

// The hub: the right frame of a screen, which widens into a bar like the left one when it is
// clicked, over the windows (they don't move). It holds Iro's actions, a line, and
// the apps' tray icons; a choice opens a card beside it toward the middle (the screenshot
// choices, an app's menu). Lives in the chassis window, so the frame, the bar and the card are
// one surface and the pointer never crosses between windows. See docs/quickshell.md ("The hub").
Item {
    id: bar

    required property string screenName
    property var themeData: ({})
    property string glassSource: ""    // the blurred wallpaper the card's glass shows
    // The apps' tray items; tests give stand-ins. Passive ones say they have nothing to show.
    property var trayItems: SystemTray.items.values
    readonly property var apps: trayItems.filter(i => i && i.status !== Status.Passive)
    // Every screen as { name, x, y, width, height }; given by tests, read from QuickShell otherwise.
    property var screens: HubState.screenList()
    readonly property var walls: HubState.wallSpans(screenName, screens)

    signal settingsRequested()
    // Settings is open on this screen: the frame grows by its width, and settings.qml draws its
    // pages there, on the frame's own glass. The bar shows beside it, its Settings button lit.
    property bool settingsOpen: false
    readonly property int settingsWidth: SettingsTabs.panelWidth

    readonly property int pad: themeData.outer_padding ?? 14
    readonly property int sideWidth: themeData.sidebar_width ?? 50
    readonly property int menuWidth: 264
    readonly property int step: 40       // a button and the space under it
    // Laid out like the left bar: tools at the top, the apps in the middle (as the workspaces),
    // Settings at the bottom, level with Power.
    readonly property int columnTop: pad + 12 - 18   // the first tool centred as far from the top as Settings from the bottom
    readonly property var tools: [
        { name: "screenshot", glyph: "󰄀" },
        { name: "color", glyph: "󰈊" }
    ]
    readonly property real toolsBottom: columnTop + tools.length * step - 4
    readonly property real settingsY: height - pad - 12 - 18   // centred on Power's line (24 high)
    readonly property real appsHeight: apps.length * step - 4
    readonly property real appsTop: Math.max(toolsBottom + 16,
                                             Math.min(settingsY - 16 - appsHeight, (height - appsHeight) / 2))

    readonly property bool open: HubState.isOpen && HubState.screen === screenName
    readonly property bool shown: open || settingsOpen   // the bar is out
    // 0 the plain frame, 1 the bar. Reverses smoothly when it changes its mind halfway.
    property bool snap: false   // fold at once, so a screenshot doesn't catch the bar
    property real grow: shown ? 1 : 0
    // Folding away from Settings, it waits with Settings' part (settingsFold) for the pages to fade.
    Behavior on grow {
        id: fold
        enabled: !bar.snap
        SequentialAnimation {
            PauseAnimation { duration: fold.targetValue === 0 && bar.settingsGrow > 0 ? Motion.durInstant : 0 }
            NumberAnimation {
                duration: fold.targetValue > 0 ? Motion.durNormal : Motion.durExit
                easing.type: Motion.easeEmphasized   // both ways: fast at first, settling at the end
            }
        }
    }
    // 0 without Settings, 1 with it; moves as the bar does, so Settings' pages and the frame keep step.
    property real settingsGrow: settingsOpen ? 1 : 0
    // Folding, it waits for Settings' pages to fade (their closeAnim), then folds.
    // Which way it goes is read from where it goes: settingsOpen may change after it started.
    Behavior on settingsGrow {
        id: settingsFold
        enabled: !bar.snap
        SequentialAnimation {
            PauseAnimation { duration: settingsFold.targetValue > 0 ? 0 : Motion.durInstant }
            NumberAnimation {
                duration: settingsFold.targetValue > 0 ? Motion.durNormal : Motion.durExit
                easing.type: Motion.easeEmphasized
            }
        }
    }
    // The right frame's width: the chassis cuts the desktop this much narrower.
    readonly property real rightWidth: pad + grow * sideWidth + settingsGrow * settingsWidth
    readonly property alias menuCard: menu

    readonly property color colBg: themeData.background ?? Defaults.background
    readonly property color colBorder: themeData.border ?? Defaults.border
    readonly property color colFg: themeData.foreground ?? Defaults.foreground
    readonly property color colMuted: themeData.foreground_muted ?? Defaults.foregroundMuted
    readonly property color colAccent: themeData.accent ?? Defaults.accent
    readonly property color colHover: themeData.surface_variant ?? Defaults.surfaceVariant
    readonly property real chassisOpacity: Glass.opacity(themeData.chassis_opacity ?? 0.92, colBg, false)

    // Where the icon of the n-th app is, from the top of the screen (for the frame's dot).
    function appY(n: int): real {
        return appsTop + n * step + 18;
    }
    readonly property int attentionIndex: apps.findIndex(i => i.status === Status.NeedsAttention)

    // A hub opened by hovering closes once the pointer has been away for a moment. One opened
    // with the key stays, until the pointer has come and gone again.
    readonly property bool pointerIn: strip.containsMouse || pinned || iconsHovered > 0 || menuHover.hovered
    property int iconsHovered: 0   // an icon's own hover hides the strip's beneath it
    // niri lets the pointer reach x == the screen's width when it is pushed into the edge, one
    // step outside the window, and says it left; the last position before that may be a few
    // steps short. From the frame's outer column of a wall it can't have gone anywhere (the
    // windows lie past the bar): it stays in until it moves again, which niri reports as
    // entering anew.
    property point lastSeen: Qt.point(-1, -1)
    property bool pinned: false
    function sawPointer(x: real, y: real): void {
        lastSeen = Qt.point(x, y);
        pinned = false;
    }
    function lostPointer(): void {
        pinned = lastSeen.x >= width - pad && HubState.isWall(walls, lastSeen.y);
    }
    onPointerInChanged: {
        if (pointerIn && open) HubState.adopt();
        checkLeave();
    }
    onOpenChanged: {
        checkLeave();
        if (open && HubState.by === "key") bar.forceActiveFocus();
    }
    Connections {
        target: HubState
        function onByChanged() { bar.checkLeave(); }
    }
    function checkLeave(): void {
        if (open && HubState.by === "hover" && !pointerIn) leave.restart();
        else leave.stop();
    }
    Timer {
        id: leave
        interval: HubState.grace
        onTriggered: if (bar.open && HubState.by === "hover" && !bar.pointerIn) HubState.close()
    }
    Keys.onEscapePressed: {
        if (HubState.view !== "") HubState.back();
        else HubState.close();
    }

    // A card beside the bar. Beside Settings the hub is closed (its column shows for Settings):
    // it opens again, which puts Settings away (shell.qml), and the card comes as the frame folds.
    function showCard(name: string, item): void {
        if (!open) HubState.open(screenName, "hover");
        HubState.show(name, item);
    }

    function shoot(action: string): void {
        snap = true;
        HubState.close();
        shot.action = action;
        shot.restart();
    }
    Timer {
        id: shot
        property string action: ""
        interval: 150   // a frame or two after the bar has folded
        onTriggered: {
            bar.snap = false;
            Quickshell.execDetached(["niri", "msg", "action", action]);
        }
    }

    // Color: niri's picker, once the bar has folded. The color goes to the clipboard as #rrggbb
    // and on top of the last few, which the card lists to copy again.
    function pickColor(): void {
        snap = true;
        HubState.close();
        pickLater.restart();
    }
    Timer {
        id: pickLater
        interval: 150
        onTriggered: {
            bar.snap = false;
            picker.running = true;
        }
    }
    Process {
        id: picker
        command: ["niri", "msg", "--json", "pick-color"]
        stdout: StdioCollector {
            onStreamFinished: {
                const hex = bar.hexOf(text);
                if (hex !== "") bar.copyColor(hex);
            }
        }
    }
    // niri answers {"rgb": [r, g, b]} from 0 to 1, or null when the pick was cancelled.
    function hexOf(answer: string): string {
        let rgb = null;
        try {
            rgb = JSON.parse(answer)?.rgb ?? null;
        } catch (e) {
            return "";
        }
        if (!Array.isArray(rgb) || rgb.length < 3) return "";
        return "#" + rgb.slice(0, 3).map(v => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, "0")).join("");
    }
    function copyColor(hex: string): void {
        Quickshell.clipboardText = hex;
        HubState.colors = [hex].concat(HubState.colors.filter(c => c !== hex)).slice(0, 5);
        Quickshell.execDetached(["notify-send", "-a", "Iro", "Color copied", hex]);
    }

    function press(app, buttons: int, y: real): void {
        if (buttons === Qt.MiddleButton) {
            app.secondaryActivate();
            HubState.close();
        } else if (buttons === Qt.RightButton || app.onlyMenu) {
            if (app.hasMenu || app.onlyMenu) {
                menu.anchorY = y;
                bar.showCard("tray", app);
            }
        } else {
            app.activate();
            HubState.close();
        }
    }

    // Watches the pointer over the right frame and the bar. Fixed, not part of the widening frame:
    // there Qt re-sends a still pointer's old position inside the moving area. It only gets the
    // pointer where the chassis takes it: the frame's outer column while closed, the bar when open.
    // Touching the frame opens nothing (apps used near the edge set it off); a click does.
    MouseArea {
        id: strip
        anchors.right: parent.right
        width: bar.pad + bar.sideWidth
        height: parent.height
        hoverEnabled: true
        readonly property bool onFrame: mouseX >= width - bar.pad
        onPositionChanged: bar.sawPointer(x + mouseX, mouseY)
        onContainsMouseChanged: if (!containsMouse) bar.lostPointer()
        onClicked: if (!bar.shown && onFrame) HubState.open(bar.screenName, "hover")
    }

    // The right frame and, opened, the bar. Clipped, so the icons come in with the frame.
    Item {
        id: side
        x: bar.width - bar.rightWidth
        width: bar.rightWidth
        height: bar.height
        clip: true

        // The pull: a short bar halfway down the frame, to show that it opens. The whole frame
        // takes the click, so it brightens while the pointer is anywhere on it. It fades as the
        // bar opens, and while an app's attention dot is on the frame instead.
        Rectangle {
            objectName: "hubPull"
            readonly property bool lit: strip.containsMouse && strip.onFrame
            readonly property bool shown: !bar.shown && bar.attentionIndex < 0
            x: side.width - bar.pad / 2 - width / 2
            y: bar.height / 2 - height / 2
            width: 3
            height: lit ? 30 : 24
            radius: 1.5
            color: bar.colFg
            opacity: shown ? (lit ? 0.8 : 0.28) : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy } }
            Behavior on height { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSnappy } }
        }

        // An app asks for attention: a dot on the frame at its icon's height, while folded.
        Rectangle {
            objectName: "hubAttention"
            readonly property bool shown: bar.attentionIndex >= 0 && !bar.shown
            width: 6
            height: 6
            radius: 3
            x: bar.pad / 2 - width / 2
            y: bar.appY(Math.max(0, bar.attentionIndex)) - height / 2
            color: bar.colAccent
            opacity: shown ? 1 : 0
            scale: shown ? 1 : 0.4
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
            Behavior on scale { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeSpring } }
        }

        // The groups, fixed to the screen's right side: the frame uncovers them as it widens.
        Item {
            id: groups
            x: side.width - (bar.sideWidth + bar.pad) / 2 - 18
            width: 36
            height: bar.height
            opacity: bar.grow
            visible: bar.grow > 0.01

        Column {
            id: toolColumn
            y: bar.columnTop
            width: 36
            spacing: 4

            Repeater {
                model: bar.tools
                delegate: HubButton {
                    id: action
                    required property var modelData
                    objectName: "hubAction-" + modelData.name
                    glyph: modelData.glyph
                    lit: HubState.view === modelData.name
                    fgColor: bar.colFg
                    mutedColor: bar.colMuted
                    accentColor: bar.colAccent
                    hoverColor: bar.colHover
                    onHoveredChanged: bar.iconsHovered += hovered ? 1 : -1
                    Component.onDestruction: if (hovered) bar.iconsHovered--
                    onClicked: {
                        menu.anchorY = bar.columnTop;   // every tool's card in one place, at the top
                        bar.showCard(modelData.name);
                    }
                }
            }
        }

        Column {
            id: column
            y: bar.appsTop
            width: 36
            spacing: 4

            Repeater {
                model: bar.apps
                delegate: HubButton {
                    id: appButton
                    required property var modelData
                    objectName: "hubApp-" + (modelData.id ?? "")
                    image: modelData.icon ?? ""
                    attention: modelData.status === Status.NeedsAttention
                    lit: HubState.view === "tray" && HubState.trayItem === modelData
                    fgColor: bar.colFg
                    mutedColor: bar.colMuted
                    accentColor: bar.colAccent
                    hoverColor: bar.colHover
                    onHoveredChanged: bar.iconsHovered += hovered ? 1 : -1
                    Component.onDestruction: if (hovered) bar.iconsHovered--
                    onClicked: buttons => bar.press(appButton.modelData, buttons, appButton.mapToItem(bar, 0, 0).y)
                    onScrolled: (delta, horizontal) => appButton.modelData.scroll(delta, horizontal)
                }
            }
        }

        HubButton {
            objectName: "hubAction-settings"
            y: bar.settingsY
            glyph: "󰒓"
            lit: bar.settingsOpen
            fgColor: bar.colFg
            mutedColor: bar.colMuted
            accentColor: bar.colAccent
            hoverColor: bar.colHover
            onHoveredChanged: bar.iconsHovered += hovered ? 1 : -1
            onClicked: {
                HubState.close();
                bar.settingsRequested();
            }
        }
        }
    }

    CardShadow { target: menu }
    WallpaperGlass { target: menu; source: bar.glassSource }   // the bar fills the screen's window
    // The card beside the bar, toward the middle, level with the icon that opened it.
    Rectangle {
        id: menu
        objectName: "hubMenu"
        property real anchorY: bar.columnTop
        // After Settings has gone and the frame has folded back to the bar: one thing at a time,
        // never a card carried along by the folding frame.
        readonly property bool shown: bar.open && HubState.view !== "" && bar.settingsGrow < 0.01
        readonly property real maxHeight: bar.height - 2 * inset - 16
        // The last view stays drawn while the card fades.
        property string drawnView: ""
        property var drawnItem: null

        x: bar.width - bar.pad - bar.sideWidth - 10 - width + (shown ? 0 : 8)   // beside the open bar
        // Level with its icon, but inside the desktop: no nearer the screen's edges than the
        // toasts' top.
        readonly property real inset: bar.pad + (bar.themeData.gaps ?? 16) - 8
        y: Math.max(inset, Math.min(anchorY - 8, bar.height - inset - height))
        width: bar.menuWidth
        height: (drawnView === "tray" ? trayMenu.height : drawnView === "color" ? colors.implicitHeight : shots.implicitHeight) + 16
        radius: Math.min(bar.themeData.container_radius ?? 16, 20)
        color: Qt.alpha(bar.colBg, bar.chassisOpacity)
        border.color: bar.colBorder
        border.width: 1
        opacity: shown ? 1 : 0
        visible: opacity > 0.01
        clip: true
        Behavior on opacity { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        Behavior on x { NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard } }
        // From one app's menu to another's it glides; appearing, it starts in place.
        Behavior on y {
            enabled: menu.visible
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
        }
        Behavior on height {
            enabled: menu.visible
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeEmphasized }
        }
        HoverHandler { id: menuHover }
        MouseArea { anchors.fill: parent }   // clicks on the card stay on it

        Connections {
            target: HubState
            function onViewChanged() {
                if (HubState.view !== "") {
                    menu.drawnView = HubState.view;
                    menu.drawnItem = HubState.trayItem;
                }
            }
            function onTrayItemChanged() {
                if (HubState.view !== "") menu.drawnItem = HubState.trayItem;
            }
        }

        Column {
            id: shots
            x: 8
            y: 8
            width: parent.width - 16
            visible: menu.drawnView === "screenshot"
            Text {
                leftPadding: 12
                topPadding: 4
                bottomPadding: 6
                text: "Screenshot"
                font.family: Type.sans
                font.pixelSize: Type.caption
                color: bar.colMuted
            }
            Repeater {
                model: [
                    { glyph: "󰆞", text: "Pick an area", hint: "Print", action: "screenshot" },
                    { glyph: "󰖯", text: "This window", hint: "Alt Print", action: "screenshot-window" },
                    { glyph: "󰍹", text: "Whole screen", hint: "Ctrl Print", action: "screenshot-screen" }
                ]
                delegate: HubRow {
                    required property var modelData
                    width: shots.width
                    glyph: modelData.glyph
                    text: modelData.text
                    hint: modelData.hint
                    fgColor: bar.colFg
                    mutedColor: bar.colMuted
                    hoverColor: bar.colHover
                    onActivated: bar.shoot(modelData.action)
                }
            }
        }

        Column {
            id: colors
            x: 8
            y: 8
            width: parent.width - 16
            visible: menu.drawnView === "color"
            Text {
                leftPadding: 12
                topPadding: 4
                bottomPadding: 6
                text: "Color"
                font.family: Type.sans
                font.pixelSize: Type.caption
                color: bar.colMuted
            }
            HubRow {
                width: colors.width
                glyph: "󰈊"
                text: "Pick from the screen"
                fgColor: bar.colFg
                mutedColor: bar.colMuted
                hoverColor: bar.colHover
                onActivated: bar.pickColor()
            }
            Repeater {
                model: HubState.colors
                delegate: HubRow {
                    required property string modelData
                    width: colors.width
                    swatch: modelData
                    text: modelData
                    hint: "Copy"
                    fgColor: bar.colFg
                    mutedColor: bar.colMuted
                    hoverColor: bar.colHover
                    onActivated: {
                        bar.copyColor(modelData);
                        HubState.close();
                    }
                }
            }
        }

        TrayMenu {
            id: trayMenu
            x: 8
            y: 8
            width: parent.width - 16
            visible: menu.drawnView === "tray"
            item: menu.drawnView === "tray" ? menu.drawnItem : null
            maxHeight: menu.maxHeight
            fgColor: bar.colFg
            mutedColor: bar.colMuted
            accentColor: bar.colAccent
            hoverColor: bar.colHover
            borderColor: bar.colBorder
            onDone: HubState.close()
        }
    }
}
