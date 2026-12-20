import QtQuick
import QtQuick.Effects

// A picture with rounded corners, on a plain box while it loads: `clip` cuts only square
// corners, so the picture is masked by a rounded shape instead (as the media player's cover)
Item {
    id: pic

    property url source
    property alias status: image.status
    property real radius: 7
    property color color: "transparent"
    property real inset: 0          // an app icon sits inside the box, a picture fills it
    property int sourceWidth: 96
    // A cover takes on the theme's colour a little: a tint given, a fifth of the way to it
    property color tint: "transparent"
    readonly property real tintAmount: tint.a > 0 ? 0.2 : 0

    // A player can name its cover's file before it has written it: a picture that fails is
    // tried again a few times
    property int tries: 0
    onSourceChanged: tries = 0
    Timer {
        id: retry
        interval: 400
        onTriggered: {
            pic.tries++;
            image.source = "";
            image.source = Qt.binding(() => pic.source);
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: pic.radius
        color: pic.color
    }
    Item {
        id: mask
        anchors.fill: image
        visible: false
        layer.enabled: true
        Rectangle {
            anchors.fill: parent
            radius: pic.radius
        }
    }
    Image {
        id: image
        source: pic.source
        anchors.fill: parent
        anchors.margins: pic.inset
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: pic.sourceWidth
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0
        onStatusChanged: if (status === Image.Error && pic.tries < 4) retry.restart()
        // An inset icon keeps its own shape; a picture takes the box's corners
        layer.enabled: pic.inset === 0
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: mask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
            colorization: pic.tintAmount
            colorizationColor: pic.tint
        }
    }
}
