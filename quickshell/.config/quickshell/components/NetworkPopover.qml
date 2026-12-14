pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Networking
import "."
import "network"
import "settings"

// The internet: a card for Wi-Fi and one for the cable, each only on a computer that has it.
// State and actions are in NetworkState.
Item {
    id: popover

    signal requestClose()
    property alias cardItem: card
    property alias wifiCard: wifiPanel
    property alias wiredCard: wiredPanel
    property alias noteCard: notePanel
    property color bgColor: Defaults.popoverBackground
    property real bgOpacity: 0.92
    property string glassSource: ""
    property color borderColor: Defaults.border
    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color urgentColor: Defaults.urgent
    property int cornerRadius: 16
    property int internalPadding: 12
    property int maxHeight: 700
    readonly property var theme: ({ accent: accentColor, foreground: fgColor, foreground_muted: mutedColor,
                                    urgent: urgentColor, border_radius: cornerRadius })
    readonly property bool animating: openAnim.running || closeAnim.running

    width: card.width
    height: card.height

    function takeFocus(): void { card.forceActiveFocus(); }

    function open(): void {
        closeAnim.stop();
        NetworkState.begin();
        visible = true;
        card.opacity = 0;
        takeFocus();
        if (Motion.speedFactor === 0) card.opacity = 1;
        else openAnim.restart();
    }

    function close(): void {
        if (!visible || closeAnim.running) return;
        NetworkState.end();
        openAnim.stop();
        if (Motion.speedFactor === 0) visible = false;
        else closeAnim.restart();
    }

    function closeInstant(): void {
        openAnim.stop();
        closeAnim.stop();
        if (NetworkState.open) NetworkState.end();
        visible = false;
    }

    NumberAnimation { id: openAnim; target: card; property: "opacity"; from: 0; to: 1; duration: Motion.durFast; easing.type: Motion.easeStandard }
    NumberAnimation {
        id: closeAnim
        target: card
        property: "opacity"
        to: 0
        duration: Motion.durFast
        easing.type: Motion.easeStandard
        onFinished: popover.visible = false
    }

    CardShadow { target: wifiPanel; via: card }
    CardShadow { target: wiredPanel; via: card }
    CardShadow { target: notePanel; via: card }
    WallpaperGlass { target: wifiPanel; via: card; source: popover.glassSource; originX: popover.x; originY: popover.y }
    WallpaperGlass { target: wiredPanel; via: card; source: popover.glassSource; originX: popover.x; originY: popover.y }
    WallpaperGlass { target: notePanel; via: card; source: popover.glassSource; originX: popover.x; originY: popover.y }
    Column {
        id: card
        x: -8 * (1 - opacity)   // out of the sidebar as it fades in, back as it fades out (as the hub's card)
        width: 320
        spacing: 10
        Keys.onEscapePressed: popover.requestClose()

        Panel {
            id: wifiPanel
            page: popover // qmllint disable incompatible-type
            visible: NetworkState.wifi !== null

            PanelHeader {
                page: popover // qmllint disable incompatible-type
                icon: "󰖩"
                title: "Wi-Fi"
                switchable: !NetworkState.blocked
                on: NetworkState.wifiOn
                onClicked: NetworkState.toggleWifi()
            }
            Unfold {
                open: NetworkState.blocked
                Note { page: popover; text: "Wi-Fi is blocked by a switch or airplane mode." } // qmllint disable incompatible-type
            }
            Unfold {
                clipOpen: false
                open: NetworkState.networks.length > 0
                gap: 10
                Item {
                    width: parent?.width ?? 0
                    height: Math.min(flick.contentHeight, Math.max(120, Math.min(400, popover.maxHeight - 260)))

                    Flickable {
                        id: flick
                        layer.enabled: visibleArea.heightRatio < 1.0
                        layer.effect: ScrollFade { view: flick }
                        width: parent.width
                        height: parent.height
                        contentHeight: list.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true

                        Column {
                            id: list
                            width: flick.width
                            spacing: 4
                            add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.durNormal; easing.type: Motion.easeStandard } }
                            move: Transition { NumberAnimation { property: "y"; duration: Motion.durNormal; easing.type: Motion.easeEmphasized } }
                            Repeater {
                                model: ScriptModel { values: NetworkState.networks }
                                NetworkRow { page: popover } // qmllint disable incompatible-type
                            }
                        }
                    }

                    ScrollPill {
                        anchors.right: parent.right
                        anchors.rightMargin: -Math.round(popover.internalPadding / 2 + 1.5)   // in the card's padding
                        grabWidth: popover.internalPadding - 2
                        view: flick
                        theme: popover.theme
                    }
                }
            }
            Unfold {
                open: NetworkState.wifiOn && NetworkState.networks.length === 0
                Note { page: popover; topPadding: 8; bottomPadding: 8; horizontalAlignment: Text.AlignHCenter; text: "Looking for networks…" } // qmllint disable incompatible-type
            }
            Unfold {
                open: NetworkState.trouble === "Sign-in needed" && !NetworkState.plugged
                gap: 12
                SettingsButton { width: parent?.width ?? 0; theme: popover.theme; text: "Sign in"; onClicked: NetworkState.signIn() }
            }
            Unfold {
                open: NetworkState.error !== ""
                Note { page: popover; text: NetworkState.error; color: popover.urgentColor } // qmllint disable incompatible-type
            }
        }

        Panel {
            id: wiredPanel
            page: popover // qmllint disable incompatible-type
            visible: NetworkState.wired.length > 0

            Column {
                width: parent.width
                spacing: 12
                Repeater {
                    model: ScriptModel { values: NetworkState.wired }
                    Column {
                        id: line
                        required property var modelData
                        readonly property bool busy: modelData?.state === ConnectionState.Connecting
                        width: parent?.width ?? 0
                        PanelHeader {
                            page: popover // qmllint disable incompatible-type
                            icon: "󰇧"
                            title: NetworkState.wired.length > 1 ? "Ethernet " + (line.modelData?.name ?? "") : "Ethernet"
                            switchable: line.modelData?.hasLink ?? false
                            on: switchable && ((line.modelData?.connected ?? false) || line.busy)
                            onClicked: NetworkState.toggleWired(line.modelData)
                        }
                        Note {
                            page: popover // qmllint disable incompatible-type
                            topPadding: 6
                            text: !(line.modelData?.hasLink ?? false) ? "No cable plugged in"
                                : line.busy ? "Connecting…"
                                : !line.modelData.connected ? "Disconnected"
                                : line.modelData === NetworkState.plugged && NetworkState.trouble !== "" ? NetworkState.trouble
                                : ["Connected", NetworkState.speed(line.modelData.linkSpeed)].filter(s => s !== "").join(", ")
                        }
                    }
                }
            }
            Unfold {
                open: NetworkState.trouble === "Sign-in needed" && NetworkState.plugged !== null
                gap: 12
                SettingsButton { width: parent?.width ?? 0; theme: popover.theme; text: "Sign in"; onClicked: NetworkState.signIn() }
            }
            Unfold {
                open: NetworkState.error !== "" && NetworkState.wifi === null
                Note { page: popover; text: NetworkState.error; color: popover.urgentColor } // qmllint disable incompatible-type
            }
        }

        Panel {
            id: notePanel
            page: popover // qmllint disable incompatible-type
            // Not from the other cards' `visible`, which is false while the popover is hidden.
            visible: NetworkState.wifi === null && NetworkState.wired.length === 0

            PanelHeader { page: popover; icon: "󰲛"; title: "Internet"; switchable: false } // qmllint disable incompatible-type
            Unfold {
                open: NetworkState.message !== ""
                Note { page: popover; text: NetworkState.message } // qmllint disable incompatible-type
            }
        }
    }
}
