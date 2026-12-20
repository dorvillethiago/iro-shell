pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import "."

Item {
    id: mediaRoot

    property color fgColor: Defaults.foreground
    property color mutedColor: Defaults.foregroundMuted
    property color accentColor: Defaults.accent
    property color surfaceColor: Defaults.surfaceVariant
    property color borderColor: Defaults.border
    property int cornerRadius: 16
    property int capsuleWidth: 42
    property int verticalPad: 8

    // What plays is MediaState's; this only shows it
    signal openRequested()          // the cover: the music, in a popover beside the side bar
    readonly property var activePlayer: MediaState.player
    readonly property bool isPlaying: MediaState.isPlaying
    readonly property bool hasMedia: MediaState.hasMedia
    readonly property string artUrl: MediaState.artUrl
    readonly property bool canPrevious: MediaState.canPrevious
    readonly property bool canNext: MediaState.canNext

    readonly property bool previousEnabled: hasMedia && canPrevious
    readonly property bool nextEnabled: hasMedia && canNext

    // The bars grow up while sound plays into the output; otherwise they rest flat, muted
    readonly property var levels: AudioSpectrum.levels
    readonly property bool audioActive: AudioSpectrum.active

    function goPrevious(): void {
        MediaState.previous();
    }

    function goNext(): void {
        MediaState.next();
    }

    function togglePlay(): void {
        MediaState.togglePlaying();
    }

    implicitWidth: capsuleWidth
    implicitHeight: capsuleCard.height
    width: implicitWidth
    height: implicitHeight

    // True whenever mouse is over any part of the capsule or its buttons
    readonly property bool isHovered: capsuleMouse.containsMouse || prevMouse.containsMouse || artMouse.containsMouse || barsMouse.containsMouse || nextMouse.containsMouse

    Rectangle {
        id: capsuleCard
        width: mediaRoot.capsuleWidth
        height: contentCol.implicitHeight + (mediaRoot.verticalPad * 2)
        anchors.horizontalCenter: parent.horizontalCenter
        radius: mediaRoot.cornerRadius === 0 ? 0 : Math.min(width / 2, mediaRoot.cornerRadius)
        color: mediaRoot.surfaceColor
        border.width: 1
        border.color: mediaRoot.isHovered
                      ? Qt.rgba(mediaRoot.accentColor.r, mediaRoot.accentColor.g, mediaRoot.accentColor.b, 0.45)
                      : mediaRoot.borderColor

        Behavior on color {
            ColorAnimation { duration: Motion.durFast }
        }
        Behavior on border.color {
            ColorAnimation { duration: Motion.durFast }
        }
        Behavior on radius {
            NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
        }

        MouseArea {
            id: capsuleMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }

        Column {
            id: contentCol
            anchors.centerIn: parent
            spacing: 6

            // 1. Top: Backwards / Previous button
            Item {
                id: prevBtn
                width: mediaRoot.capsuleWidth - 8
                height: 22
                anchors.horizontalCenter: parent.horizontalCenter
                scale: !mediaRoot.previousEnabled ? 1.0 : (prevMouse.pressed ? Motion.scalePress : (prevMouse.containsMouse ? 1.15 : 1.0))

                Behavior on scale {
                    NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSpring }
                }

                Text {
                    anchors.centerIn: parent
                    text: "󰒮"
                    color: !mediaRoot.previousEnabled
                           ? mediaRoot.mutedColor
                           : (prevMouse.containsMouse ? mediaRoot.accentColor : mediaRoot.fgColor)
                    opacity: mediaRoot.previousEnabled ? 1.0 : 0.5
                    font.family: Type.glyphs
                    font.pixelSize: 15

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
                    }
                }

                MouseArea {
                    id: prevMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: mediaRoot.previousEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: mediaRoot.goPrevious()
                }
            }

            // 2. Middle: Picture of the current media (Album art / Track art)
            Item {
                id: artItem
                readonly property int artSize: Math.max(24, mediaRoot.capsuleWidth - 12)
                readonly property int artRadius: mediaRoot.cornerRadius === 0 ? 0 : Math.round(artSize * 0.22)
                width: artSize
                height: artSize
                anchors.horizontalCenter: parent.horizontalCenter
                scale: artMouse.pressed ? Motion.scalePress : (artMouse.containsMouse ? 1.05 : 1.0)

                Behavior on scale {
                    NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSpring }
                }

                // Soft rounded squircle mask for album art
                Rectangle {
                    id: artMask
                    anchors.fill: parent
                    radius: artItem.artRadius
                    visible: false
                    layer.enabled: true

                    Behavior on radius {
                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                    }
                }

                // Displayed album art image
                Image {
                    id: artImage
                    anchors.fill: parent
                    source: mediaRoot.artUrl
                    sourceSize.width: artItem.artSize * 2
                    sourceSize.height: artItem.artSize * 2
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    mipmap: true
                    asynchronous: true
                    visible: status === Image.Ready

                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: artMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }
                }

                // Fallback placeholder when no art or player idle
                Rectangle {
                    id: artFallback
                    anchors.fill: parent
                    visible: artImage.status !== Image.Ready
                    radius: artItem.artRadius
                    color: Qt.rgba(mediaRoot.accentColor.r, mediaRoot.accentColor.g, mediaRoot.accentColor.b, 0.12)
                    border.width: 1
                    border.color: (artMouse.containsMouse && mediaRoot.hasMedia)
                                  ? mediaRoot.accentColor
                                  : Qt.rgba(mediaRoot.borderColor.r, mediaRoot.borderColor.g, mediaRoot.borderColor.b, 0.6)

                    Behavior on radius {
                        NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Motion.durFast }
                    }

                    Item {
                        anchors.centerIn: parent
                        width: 14
                        height: 14

                        // A note, without a cover
                        Text {
                            anchors.centerIn: parent
                            text: "󰝚"
                            color: mediaRoot.accentColor
                            font.family: Type.glyphs
                            font.pixelSize: 14
                            Behavior on color {
                                ColorAnimation { duration: Motion.durFast }
                            }
                        }


                    }
                }

                MouseArea {
                    id: artMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mediaRoot.openRequested()
                }
            }

            // 3. The sound, as four bars. Same space whether or not anything plays;
            // a click plays or pauses.
            Item {
                id: barsItem
                width: mediaRoot.capsuleWidth - 8
                height: 18
                anchors.horizontalCenter: parent.horizontalCenter

                Row {
                    anchors.centerIn: parent
                    spacing: 2.5

                    Repeater {
                        model: 4

                        Item {
                            id: barSlot
                            required property int index
                            width: 3
                            height: barsItem.height

                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: mediaRoot.audioActive
                                        ? Math.max(3, Math.min(18, 3 + (mediaRoot.levels[barSlot.index] || 0) * 15))
                                        : 3
                                radius: 1.5
                                color: mediaRoot.audioActive ? mediaRoot.accentColor : mediaRoot.mutedColor
                                opacity: mediaRoot.audioActive ? 1.0 : 0.6

                                Behavior on height {
                                    NumberAnimation { duration: 65; easing.type: Easing.OutQuad }
                                }
                                Behavior on color {
                                    ColorAnimation { duration: Motion.durNormal }
                                }
                                Behavior on opacity {
                                    NumberAnimation { duration: Motion.durNormal; easing.type: Motion.easeStandard }
                                }
                            }
                        }
                    }
                }

                MouseArea {
                    id: barsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: mediaRoot.hasMedia ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: mediaRoot.togglePlay()
                }
            }

            // 4. Bottom: Forwards / Next button
            Item {
                id: nextBtn
                width: mediaRoot.capsuleWidth - 8
                height: 22
                anchors.horizontalCenter: parent.horizontalCenter
                scale: !mediaRoot.nextEnabled ? 1.0 : (nextMouse.pressed ? Motion.scalePress : (nextMouse.containsMouse ? 1.15 : 1.0))

                Behavior on scale {
                    NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeSpring }
                }

                Text {
                    anchors.centerIn: parent
                    text: "󰒭"
                    color: !mediaRoot.nextEnabled
                           ? mediaRoot.mutedColor
                           : (nextMouse.containsMouse ? mediaRoot.accentColor : mediaRoot.fgColor)
                    opacity: mediaRoot.nextEnabled ? 1.0 : 0.5
                    font.family: Type.glyphs
                    font.pixelSize: 15

                    Behavior on color {
                        ColorAnimation { duration: Motion.durFast }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: Motion.durFast; easing.type: Motion.easeStandard }
                    }
                }

                MouseArea {
                    id: nextMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: mediaRoot.nextEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: mediaRoot.goNext()
                }
            }
        }
    }
}
