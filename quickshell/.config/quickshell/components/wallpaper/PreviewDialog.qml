pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import ".."
import "../settings"

// A Wallhaven or Bing picture, big: Try shows it on the desktop from the cache, Download keeps it in
// ~/Wallpapers (one being tried stays on screen), and a downloaded one has Use it.
// Over the whole Settings dialog; the Wallpaper page downloads and switches.
Item {
    id: preview

    required property WallpaperPage page
    readonly property var theme: page.themeData
    property var item: null
    property bool isOpen: false
    property string errorMessage: ""
    signal peekRequested(var item)   // Settings shows it over the whole screen
    readonly property bool installing: item !== null && page.installingId === item.id
    // Downloaded: in the gallery, or just now (before the gallery's rescan has it).
    property string fetchedPath: ""
    readonly property string installedPath: !item ? "" : page.installedPath(item.id) || fetchedPath
    readonly property bool inUse: item !== null && page.inUse(item.id)
    readonly property bool starred: installedPath !== "" && page.isFavorite(installedPath)
    readonly property int containerRadius: theme.container_radius ?? ((theme.border_radius ?? 16) === 0 ? 0 : 16)

    function open(it): void {
        item = it;
        fetchedPath = "";
        errorMessage = "";
        isOpen = true;
        measure();
    }

    // The look this picture would give, measured from a small thumbnail; only
    // needed when the accent or the look follows the wallpaper.
    property var measured: null
    property string measuredId: ""
    function measure(): void {
        if (!item || measuredId === item.id || !(theme.auto_accent || theme.auto_look)) return;
        measured = null;
        measuredId = item.id;
        measureProc.running = false;
        measureProc.command = ["python3", page.scriptFor(item.id), "measure", item.id];
        measureProc.running = true;
    }
    Process {
        id: measureProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const m = JSON.parse(text);
                    if (preview.item && preview.measuredId === preview.item.id && Array.isArray(m.hues)) preview.measured = m;
                } catch (e) {}
            }
        }
    }

    function close(): void {
        if (!installing) isOpen = false;
    }

    Connections {
        target: preview.page
        function onInstalled(id: string, path: string): void {
            if (preview.item && id === preview.item.id && !preview.page.installTrying) preview.fetchedPath = path;
        }
        function onInstallFailed(id: string, message: string): void {
            if (preview.item && id === preview.item.id) preview.errorMessage = message;
        }
    }

    visible: opacity > 0.001
    opacity: isOpen ? 1 : 0
    Behavior on opacity {
        NumberAnimation { duration: preview.isOpen ? Motion.durNormal : Motion.durFast; easing.type: Motion.easeStandard }
    }

    Scrim {
        dim: 0.65
        onClicked: preview.close()
    }

    Rectangle {
        id: card
        width: Math.min(preview.width - 80, 960)
        height: content.implicitHeight + 40
        anchors.centerIn: parent
        radius: preview.containerRadius
        color: preview.theme.surface ?? Defaults.surface
        border.width: 1
        border.color: preview.theme.border ?? Defaults.border
        scale: preview.isOpen ? 1 : 0.94
        Behavior on scale {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeSpring; easing.overshoot: Motion.overshootBounce }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: (mouse) => { mouse.accepted = true; }
        }

        Column {
            id: content
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 20
            spacing: 14

            Item {
                id: frame
                width: parent.width
                height: Math.round(width * 9 / 16)

                Rectangle {
                    id: mask
                    anchors.fill: parent
                    radius: preview.page.cardRadius
                    visible: false
                    layer.enabled: true
                }

                Rectangle {
                    anchors.fill: parent
                    radius: preview.page.cardRadius
                    color: preview.theme.surface_variant ?? Defaults.surfaceVariant
                }

                // The small picture at once, the full one over it once it has come.
                Item {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: mask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }

                    Image {
                        anchors.fill: parent
                        source: preview.item?.thumb ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    Image {
                        id: full
                        anchors.fill: parent
                        source: preview.isOpen ? (preview.item?.picture ?? "") : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: frame.width * 2
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                    }

                    LookOverlay {
                        anchors.fill: parent
                        themeData: preview.theme
                        measured: preview.item && preview.measuredId === preview.item.id ? preview.measured : null
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 10
                    visible: full.status === Image.Loading
                    height: 20
                    width: loading.implicitWidth + 14
                    radius: (preview.theme.border_radius ?? 16) === 0 ? 0 : 6
                    color: Qt.rgba(0, 0, 0, 0.65)
                    Label { id: loading; theme: preview.theme; role: "badge"; color: Defaults.white; anchors.centerIn: parent; text: "Loading the full picture " + Math.round(full.progress * 100) + "%" }
                }
            }

            Label {
                theme: preview.theme
                width: parent.width
                visible: preview.errorMessage !== ""
                color: preview.theme.urgent ?? Defaults.urgent
                wrapMode: Text.Wrap
                text: "Error: " + preview.errorMessage
            }

            // The last pictures seen, to step between without reordering them; this one outlined.
            Item {
                id: strip
                readonly property bool shown: preview.page.seen.length > 1
                width: parent.width
                height: shown ? stripColumn.implicitHeight : 0
                opacity: shown ? 1 : 0
                visible: height > 0
                clip: true
                Behavior on height { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                Behavior on opacity { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }

                Column {
                    id: stripColumn
                    width: parent.width
                    spacing: 8
                    Label { theme: preview.theme; role: "caption"; muted: true; text: "Recently seen" }
                    Row {
                        spacing: 8
                        Repeater {
                            model: ScriptModel {
                                values: preview.page.seen.slice(0, 6)
                                objectProp: "id"
                            }
                            SeenTile {
                                required property var modelData
                                page: preview.page // qmllint disable incompatible-type
                                entry: modelData
                                width: 96
                                marked: preview.item !== null && preview.item.id === modelData.id
                                onPicked: (e) => preview.open(e)
                            }
                        }
                    }
                }
            }

            Label {
                theme: preview.theme
                face: "mono"
                muted: true
                text: {
                    const it = preview.item;
                    if (!it) return "";
                    if (preview.page.isBing(it.id))   // its credit, as Bing's licence asks
                        return (it.resolution ?? "").replace("x", " × ") + "  ·  " + (it.credit || "bing.com");
                    const mb = (it.size ?? 0) / 1048576;
                    return (it.resolution ?? "").replace("x", " × ") + "  ·  " + (mb >= 10 ? Math.round(mb) : mb.toFixed(1)) + " MB  ·  wallhaven.cc";
                }
            }

            Item {
                width: parent.width
                height: buttons.height

                Row {
                    // Star, only for wallpapers you have: it folds in once this one is, gap and all.
                    Item {
                        id: starBox
                        readonly property bool shown: preview.installedPath !== ""
                        width: shown ? starButton.width + 8 : 0
                        height: 32
                        clip: true
                        Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                        SettingsButton {
                            id: starButton
                            theme: preview.theme
                            height: 32
                            opacity: starBox.shown ? 1 : 0
                            enabled: starBox.shown
                            icon: preview.starred ? "󰓎" : "󰓒"
                            text: preview.starred ? "Starred" : "Star"
                            onClicked: preview.page.toggleFavorite(preview.installedPath)
                            Connections {
                                target: preview
                                function onStarredChanged(): void {
                                    if (preview.starred && preview.isOpen) starButton.pop();
                                }
                            }
                        }
                    }
                    SettingsButton {
                        theme: preview.theme
                        height: 32
                        icon: "󰋩"
                        text: "More like this"
                        visible: !preview.page.isBing(preview.item?.id)   // Wallhaven's alone
                        enabled: !preview.installing
                        onClicked: {
                            preview.page.moreLike(preview.item);
                            preview.close();
                        }
                    }
                    Item { width: 8; height: 32 }
                    // Over the whole screen, as it would look on the desktop; before it's tried too.
                    SettingsButton {
                        theme: preview.theme
                        height: 32
                        icon: "󰊓"
                        text: "See it full screen"
                        onClicked: preview.peekRequested(preview.item)
                    }
                }

                Row {
                    id: buttons
                    anchors.right: parent.right
                    readonly property bool free: !preview.installing && preview.page.installingId === "" && !preview.page.changing
                    SettingsButton { theme: preview.theme; height: 32; text: "Close"; enabled: !preview.installing; onClicked: preview.close() }
                    // Try, until it's on the desktop or downloaded; then it folds away, gap and all.
                    Item {
                        id: tryBox
                        readonly property bool shown: preview.installedPath === "" && !preview.inUse
                        onShownChanged: if (shown) tryButton.text = tryButton.label
                        width: shown ? tryButton.width + 8 : 0
                        height: 32
                        clip: true
                        Behavior on width { NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                        SettingsButton {
                            id: tryButton
                            x: 8
                            theme: preview.theme
                            height: 32
                            opacity: tryBox.shown ? (enabled ? 1 : 0.45) : 0
                            enabled: tryBox.shown && buttons.free
                            // Folding away it keeps the label it has, so it doesn't flash "Try" again.
                            readonly property string label: preview.installing && preview.page.installTrying ? "Downloading" : "Try"
                            onLabelChanged: if (tryBox.shown) text = label
                            text: "Try"
                            onClicked: {
                                preview.errorMessage = "";
                                preview.page.install(preview.item, true);
                            }
                        }
                    }
                    Item { width: 8; height: 32 }
                    SettingsButton {
                        theme: preview.theme
                        height: 32
                        kind: "primary"
                        // Downloaded already: only switched to. In use and downloaded: nothing left to do.
                        enabled: !(preview.inUse && preview.installedPath !== "") && buttons.free
                        text: preview.installedPath === "" ? (preview.installing && !preview.page.installTrying ? "Downloading" : "Download")
                            : preview.inUse ? "In use" : "Use it"
                        onClicked: {
                            preview.errorMessage = "";
                            if (preview.installedPath !== "") {
                                preview.page.selectWallpaper(preview.installedPath);
                                preview.isOpen = false;
                            } else {
                                preview.page.install(preview.item, false);
                            }
                        }
                    }
                }
            }
        }
    }
}
