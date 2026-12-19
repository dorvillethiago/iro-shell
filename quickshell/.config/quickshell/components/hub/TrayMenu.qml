pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import ".."
import "../settings"

// An app's tray menu, drawn in the hub. A submenu takes the place of the list, with a row that
// leads back, instead of opening another window beside it.
Item {
    id: trayMenu

    property var item: null          // the tray item (SystemTrayItem, or a stand-in in tests)
    property real maxHeight: 600
    property bool showTitle: true    // off where the app's name is shown above it (a submenu's stays)
    // Taller than it may be: only then a scroll bar and faded edges (while it fills in, its height
    // trails what it holds for a moment, which would flash them)
    readonly property bool overflows: column.implicitHeight > maxHeight
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color hoverColor: Defaults.surfaceVariant
    property color borderColor: Defaults.border

    signal done()                     // an entry ran: the hub closes

    // Menus entered, deepest last; the app's own menu is first.
    property var path: []
    readonly property var current: path.length > 0 ? path[path.length - 1] : (item?.menu ?? null)
    // A real menu is read through QsMenuOpener; a stand-in lists its entries in `children`.
    readonly property bool real: current !== null && typeof current.children === "undefined"
    readonly property var entries: real ? (opener.children?.values ?? []) : (current?.children ?? [])
    readonly property string title: path.length > 0 ? clean(path[path.length - 1].text)
                                   : (trayMenu.item?.tooltipTitle || trayMenu.item?.title || trayMenu.item?.id || "")

    onItemChanged: path = []

    // An app's menu arrives a moment after it is asked for (over D-Bus). Until it does, the menu
    // drawn before stays, so switching apps doesn't flash an empty card; after `patience` with
    // nothing, the menu is taken as empty.
    // Which menu `held` is, and which one was given up on: the order in which `current` and
    // `entries` change isn't fixed, so the wait is decided by which menu, not by the order.
    property var held: []
    property string heldTitle: ""
    property var heldFor: null
    property var gaveUpOn: null
    property bool waiting: false
    readonly property int patience: 400
    // Decided once a switch has settled: the title, the menu and its entries change one by one,
    // and in between the entries can still be the last app's.
    onCurrentChanged: {
        waitLimit.stop();
        Qt.callLater(sync);
    }
    onEntriesChanged: Qt.callLater(sync)
    onTitleChanged: Qt.callLater(sync)
    function sync(): void {
        if (entries.length === 0 && current !== heldFor && current !== gaveUpOn) {
            if (!waitLimit.running) waitLimit.restart();
            waiting = true;
            return;
        }
        waiting = false;
        waitLimit.stop();
        held = entries;
        heldTitle = title;
        heldFor = current;
    }
    Timer {
        id: waitLimit
        interval: trayMenu.patience
        onTriggered: {
            trayMenu.gaveUpOn = trayMenu.current;
            trayMenu.sync();
        }
    }

    QsMenuOpener {
        id: opener
        menu: trayMenu.real ? trayMenu.current : null
    }

    // Menu labels mark their access key with "_" ("__" is a real one).
    function clean(text): string {
        return String(text ?? "").replace(/__/g, "\u0001").replace(/_/g, "").replace(/\u0001/g, "_");
    }
    function choose(entry): void {
        if (!entry || !entry.enabled || entry.isSeparator) return;
        if (entry.hasChildren) {
            path = path.concat([entry]);
            return;
        }
        entry.triggered();
        trayMenu.done();
    }

    width: parent?.width ?? 0
    implicitHeight: Math.min(maxHeight, column.implicitHeight)
    height: implicitHeight

    Flickable {
        id: list
        layer.enabled: trayMenu.overflows
        layer.effect: ScrollFade { view: list }
        anchors.fill: parent
        contentHeight: column.implicitHeight
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: column
            width: list.width

            Text {
                visible: trayMenu.showTitle || trayMenu.path.length > 0
                width: parent.width
                leftPadding: 12
                topPadding: 4
                bottomPadding: 6
                text: trayMenu.heldTitle
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: Type.sans
                font.pixelSize: Type.caption
                color: trayMenu.mutedColor
            }

            HubRow {
                visible: trayMenu.path.length > 0
                back: true
                text: "Back"
                fgColor: trayMenu.fgColor
                mutedColor: trayMenu.mutedColor
                hoverColor: trayMenu.hoverColor
                onActivated: trayMenu.path = trayMenu.path.slice(0, -1)
            }

            Repeater {
                model: trayMenu.held
                delegate: Item {
                    id: slot
                    required property var modelData
                    readonly property var entry: modelData
                    width: column.width
                    height: entry?.isSeparator ? 13 : 34

                    Rectangle {
                        visible: slot.entry?.isSeparator ?? false
                        x: 8
                        y: 6
                        width: parent.width - 16
                        height: 1
                        color: trayMenu.borderColor
                    }
                    HubRow {
                        visible: !(slot.entry?.isSeparator ?? false)
                        text: trayMenu.clean(slot.entry?.text)
                        image: slot.entry?.icon ?? ""
                        usable: slot.entry?.enabled ?? false
                        checkable: (slot.entry?.buttonType ?? QsMenuButtonType.None) !== QsMenuButtonType.None
                        radio: slot.entry?.buttonType === QsMenuButtonType.RadioButton
                        checked: slot.entry?.checkState === Qt.Checked
                        more: slot.entry?.hasChildren ?? false
                        fgColor: trayMenu.fgColor
                        mutedColor: trayMenu.mutedColor
                        accentColor: trayMenu.accentColor
                        hoverColor: trayMenu.hoverColor
                        onActivated: trayMenu.choose(slot.entry)
                    }
                }
            }

            Text {
                visible: !trayMenu.waiting && trayMenu.held.length === 0
                width: parent.width
                leftPadding: 12
                topPadding: 6
                bottomPadding: 8
                text: "This app has nothing in its menu"
                font.family: Type.sans
                font.pixelSize: Type.body
                color: trayMenu.mutedColor
            }
        }
    }

    ScrollPill {
        visible: trayMenu.overflows
        anchors.right: parent.right
        anchors.rightMargin: -6
        grabWidth: 8
        view: list
        theme: ({ accent: trayMenu.accentColor })
    }
}
