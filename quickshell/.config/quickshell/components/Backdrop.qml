import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: backdropWin

    required property var screenTarget
    screen: screenTarget
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "niri-overview-backdrop"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // The blurred wallpaper. A new one loads behind the one shown and fades in once it's
    // ready, so a reload never leaves the overview blank: one wallpaper change reloads it
    // several times (state.json, wallpaper.py, theme.json), and an Image that reloads shows
    // nothing until it has decoded again.
    Item {
        id: blur
        anchors.fill: parent

        readonly property string wanted: root.backdropSource
        property bool aFront: true
        readonly property Image front: aFront ? a : b
        readonly property Image back: aFront ? b : a
        property string shown: ""     // the source of the front image
        property string loading: ""   // and of the back one, while it loads
        property bool busy: false

        onWantedChanged: next()
        Component.onCompleted: next()

        function next(): void {
            if (busy || wanted === shown)
                return;
            busy = true;
            back.opacity = 0;
            back.z = 1;
            front.z = 0;
            loading = wanted;
            back.source = loading;
            loaded(back);
        }

        function loaded(img: Image): void {
            if (!busy || img !== back || reveal.running)
                return;
            if (img.status === Image.Ready) {
                reveal.start();
            } else if (img.status === Image.Error) {
                // Keep what's shown; the next reload tries again.
                img.source = "";
                busy = false;
                if (wanted !== loading)
                    next();
            }
        }

        function swap(): void {
            const old = front;
            shown = loading;
            aFront = !aFront;
            old.source = "";
            old.opacity = 0;
            busy = false;
            next();
        }

        NumberAnimation {
            id: reveal
            target: blur.back
            property: "opacity"
            to: 1
            duration: Motion.durSlow
            easing.type: Motion.easeStandard
            onFinished: blur.swap()
        }

        Image {
            id: a
            objectName: "backdropA"
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            opacity: 0
            onStatusChanged: blur.loaded(a)
        }

        Image {
            id: b
            objectName: "backdropB"
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            opacity: 0
            onStatusChanged: blur.loaded(b)
        }
    }

    // Subtle dark scrim so workspace thumbnails and active windows pop in overview
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.25)
    }
}
