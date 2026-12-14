import QtQuick
import "."
import "bluetooth"
import "settings"

// Bluetooth: connected devices first, then the others, and new ones on request.
// State and actions are in BluetoothState.
Item {
    id: popover

    signal requestClose()
    property alias cardItem: card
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

    component Note: Text {
        width: parent?.width ?? 0
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        font.family: Type.sans
        font.pixelSize: Type.caption
        color: popover.mutedColor
    }
    component Title: Text {
        anchors.verticalCenter: parent?.verticalCenter
        font.family: Type.sans
        font.pixelSize: Type.heading
        font.weight: Type.strong
        color: popover.fgColor
    }

    function open(): void {
        closeAnim.stop();
        BluetoothState.begin();
        visible = true;
        card.opacity = 0;
        card.forceActiveFocus();
        if (Motion.speedFactor === 0) card.opacity = 1;
        else openAnim.restart();
    }

    function close(): void {
        if (!visible || closeAnim.running) return;
        BluetoothState.end();
        openAnim.stop();
        if (Motion.speedFactor === 0) visible = false;
        else closeAnim.restart();
    }

    function closeInstant(): void {
        openAnim.stop();
        closeAnim.stop();
        if (BluetoothState.open) BluetoothState.end();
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

    CardShadow { target: card }
    WallpaperGlass { target: card; source: popover.glassSource; originX: popover.x; originY: popover.y }
    Rectangle {
        id: card
        x: -8 * (1 - opacity)   // out of the sidebar as it fades in, back as it fades out (as the hub's card)
        width: 320
        height: col.implicitHeight + popover.internalPadding * 2
        radius: popover.cornerRadius
        color: Qt.alpha(popover.bgColor, popover.bgOpacity)
        border.color: popover.borderColor
        border.width: 1
        clip: true
        Keys.onEscapePressed: popover.requestClose()

        MouseArea { anchors.fill: parent }   // or a click on the card closes it

        Column {
            id: col
            x: popover.internalPadding
            y: popover.internalPadding
            width: parent.width - popover.internalPadding * 2

            Item {
                width: parent.width
                height: 24
                Row {
                    height: parent.height
                    spacing: 8
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰂯"
                        font.family: Type.glyphs
                        font.pixelSize: 16
                        color: BluetoothState.on ? popover.accentColor : popover.mutedColor
                        Behavior on color { ColorAnimation { duration: Motion.durFast } }
                    }
                    Title { text: "Bluetooth" }
                }
                Toggle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: BluetoothState.adapter !== null && !BluetoothState.blocked
                    theme: popover.theme
                    on: BluetoothState.on
                    onClicked: BluetoothState.togglePower()
                }
            }

            Unfold {
                open: BluetoothState.message !== ""
                Note { text: BluetoothState.message }
            }

            Unfold {
                clipOpen: false
                open: BluetoothState.on && (BluetoothState.paired.length > 0 || BluetoothState.adding)
                gap: 10
                Item {
                    width: parent?.width ?? 0
                    height: Math.min(flick.contentHeight, Math.max(120, popover.maxHeight - 320))

                    Flickable {
                        id: flick
                        layer.enabled: visibleArea.heightRatio < 1.0
                        layer.effect: ScrollFade { view: flick }
                        width: parent.width
                        height: parent.height
                        contentHeight: lists.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true

                        Column {
                            id: lists
                            width: flick.width

                            DeviceList {
                                page: popover // qmllint disable incompatible-type
                                devices: BluetoothState.paired
                            }
                            Unfold {
                                open: BluetoothState.adding
                                Column {
                                    width: parent?.width ?? 0
                                    spacing: 6
                                    Item {
                                        width: parent.width
                                        height: 24
                                        Title { text: "Nearby" }
                                        Note {
                                            anchors.verticalCenter: parent.verticalCenter
                                            horizontalAlignment: Text.AlignRight
                                            text: "Looking…"
                                        }
                                    }
                                    DeviceList {
                                        page: popover // qmllint disable incompatible-type
                                        devices: BluetoothState.nearby
                                    }
                                    Note {
                                        visible: BluetoothState.nearby.length === 0
                                        text: "Put the device in pairing mode."
                                    }
                                }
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
                open: BluetoothState.on && BluetoothState.paired.length === 0 && !BluetoothState.adding
                Note {
                    topPadding: 8
                    bottomPadding: 8
                    horizontalAlignment: Text.AlignHCenter
                    text: "No devices yet"
                }
            }

            Unfold {
                open: BluetoothState.question !== null
                gap: 12
                PairingPrompt {
                    page: popover // qmllint disable incompatible-type
                    question: BluetoothState.question
                }
            }

            Unfold {
                open: BluetoothState.error !== ""
                Note { text: BluetoothState.error; color: popover.urgentColor }
            }

            Unfold {
                open: BluetoothState.on
                gap: 12
                SettingsButton {
                    width: parent?.width ?? 0
                    theme: popover.theme
                    icon: BluetoothState.adding ? "󰅖" : "󰐕"
                    text: BluetoothState.adding ? "Stop looking" : "Add a device"
                    onClicked: BluetoothState.adding ? BluetoothState.stopAdding() : BluetoothState.startAdding()
                }
            }
        }
    }
}
