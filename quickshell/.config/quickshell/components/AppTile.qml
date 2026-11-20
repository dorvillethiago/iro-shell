import QtQuick
import QtQuick.Effects

// One app tile: normalized, rounded icon + name rotated 90° (reads top-to-bottom).
// FocusedApp owns two of these and cross-animates them ("focus pull"): `opacity`
// fades the whole tile, `blur` defocuses the icon only (text never blurs).
// Both are 0/1 at rest, so the tile is pixel-crisp when idle.
Item {
    id: tile

    property string name: ""
    property string iconSource: ""
    property bool hovered: false

    property string fontFamily: ""
    property color fgColor: "#e0e0e0"
    property color mutedColor: "#888888"
    property color accentColor: "#90d5ff"
    property int iconSize: 26
    property int iconRadius: Math.round(iconSize * 0.22)
    property int maxNameLength: 220

    // Transition state: icon defocus, 0 (sharp) .. 1 (fully out of focus).
    property real blur: 0

    implicitWidth: content.width
    implicitHeight: content.height
    visible: opacity > 0.001

    Column {
        id: content
        anchors.centerIn: parent
        spacing: 10

        Item {
            id: iconBox
            width: tile.iconSize
            height: tile.iconSize
            anchors.horizontalCenter: parent.horizontalCenter

            // Defocus layer exists only mid-transition, so the icon is crisp at rest.
            layer.enabled: tile.blur > 0.01
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: tile.blur
                blurMax: 10
                autoPaddingEnabled: true
            }

            // --- Icon normalization ------------------------------------------
            // Icons ship with very different built-in padding (WhatsApp's circle is
            // full-bleed, theme icons keep a ~10% margin, ...). Once per icon we:
            //  1. trim: measure the opaque bounding box and scale it to fill the box;
            //  2. optical balance: shapes that fill their bbox (squares) look heavier
            //     than circles at equal width, so scale by (circleFill / fill)^k.
            // `norm` holds the result in box-relative units (0..1).
            readonly property real circleFill: 0.785   // π/4: area of a circle in its bbox
            readonly property real opticalStrength: 0.4
            property var norm: ({ x: 0, y: 0, w: 1, h: 1, k: 1 })
            property bool measured: false

            readonly property real s: tile.iconSize
            readonly property real side: Math.max(norm.w, norm.h)  // longest opaque side
            // Final displayed scale of the full image, relative to the box.
            readonly property real imgScale: Math.min(1.6, norm.k / side)

            readonly property real dpr: Screen.devicePixelRatio || 1
            readonly property size layerSize: Qt.size(Math.ceil(s * dpr), Math.ceil(s * dpr))

            // Hidden high-res copy used only for measuring (never displayed).
            Image {
                id: probeImg
                visible: false
                source: tile.iconSource
                sourceSize.width: 128
                sourceSize.height: 128
                asynchronous: true
                onStatusChanged: {
                    iconBox.measured = false;
                    if (status === Image.Ready) probe.requestPaint();
                }
            }

            // Layer source: the icon positioned so its opaque bbox is centred and sized.
            Item {
                id: iconLayer
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.textureSize: iconBox.layerSize  // native pixels, incl. fractional scaling

                Image {
                    id: icon
                    width: Math.round(iconBox.s * iconBox.imgScale)
                    height: width
                    // Whole-pixel positions: subpixel offsets blur the layer texture.
                    x: Math.round(iconBox.s / 2 - (iconBox.norm.x + iconBox.norm.w / 2) * width)
                    y: Math.round(iconBox.s / 2 - (iconBox.norm.y + iconBox.norm.h / 2) * height)
                    source: tile.iconSource
                    // Rasterize at the exact on-screen size: SVGs render crisp, PNGs are
                    // downscaled once with high quality (no runtime mipmap minification).
                    sourceSize.width: Math.ceil(width * iconBox.dpr)
                    sourceSize.height: Math.ceil(height * iconBox.dpr)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: false
                    asynchronous: true
                }
            }

            // Off-screen measurement: draw once, read alpha, then clear (stays transparent).
            Canvas {
                id: probe
                readonly property int n: 64
                width: n
                height: n
                anchors.centerIn: parent
                opacity: 0
                enabled: false

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, n, n);
                    if (probeImg.status !== Image.Ready || probeImg.implicitWidth <= 0) return;

                    // Same aspect-fit placement the Image uses, at probe resolution.
                    const f = n / Math.max(probeImg.implicitWidth, probeImg.implicitHeight);
                    const dw = probeImg.implicitWidth * f, dh = probeImg.implicitHeight * f;
                    ctx.drawImage(probeImg, (n - dw) / 2, (n - dh) / 2, dw, dh);
                    const px = ctx.getImageData(0, 0, n, n).data;
                    ctx.clearRect(0, 0, n, n);

                    let minX = n, minY = n, maxX = -1, maxY = -1, filled = 0;
                    for (let y = 0; y < n; y++) {
                        for (let x = 0; x < n; x++) {
                            if (px[(y * n + x) * 4 + 3] > 40) {
                                filled++;
                                if (x < minX) minX = x;
                                if (x > maxX) maxX = x;
                                if (y < minY) minY = y;
                                if (y > maxY) maxY = y;
                            }
                        }
                    }
                    if (maxX < 0) {  // fully transparent: leave as-is
                        iconBox.norm = { x: 0, y: 0, w: 1, h: 1, k: 1 };
                    } else {
                        const bw = maxX - minX + 1, bh = maxY - minY + 1;
                        const fill = filled / (bw * bh);
                        const k = Math.max(0.85, Math.min(1.1,
                            Math.pow(iconBox.circleFill / fill, iconBox.opticalStrength)));
                        iconBox.norm = { x: minX / n, y: minY / n, w: bw / n, h: bh / n, k: k };
                    }
                    iconBox.measured = true;
                }
            }

            // Rounded mask over the *visible* shape, so full-bleed squares (e.g. Notion)
            // get soft corners; circles and transparent-padded icons are unaffected.
            Item {
                id: iconMask
                anchors.fill: parent
                layer.enabled: true
                layer.textureSize: iconBox.layerSize
                visible: false

                Rectangle {
                    readonly property real cw: iconBox.norm.w * icon.width
                    readonly property real ch: iconBox.norm.h * icon.height
                    width: cw
                    height: ch
                    x: (iconBox.s - cw) / 2
                    y: (iconBox.s - ch) / 2
                    radius: tile.iconRadius * Math.max(cw, ch) / iconBox.s
                }
            }

            MultiEffect {
                anchors.fill: parent
                source: iconLayer
                visible: icon.status === Image.Ready && iconBox.measured
                maskEnabled: true
                maskSource: iconMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0  // anti-aliased corners
            }

            // Fallback when there's no resolvable icon: first letter in an accent ring.
            Rectangle {
                anchors.fill: parent
                visible: icon.status !== Image.Ready
                radius: width / 2
                color: "transparent"
                border.width: 1.5
                border.color: tile.accentColor

                Text {
                    anchors.centerIn: parent
                    text: tile.name.charAt(0).toUpperCase()
                    color: tile.accentColor
                    font.pixelSize: 13
                    font.bold: true
                }
            }
        }

        // Rotated 90° (reads top-to-bottom, like a book spine).
        Item {
            id: nameBox
            anchors.horizontalCenter: parent.horizontalCenter
            width: nameText.height
            height: Math.min(nameText.implicitWidth, tile.maxNameLength)

            Text {
                id: nameText
                anchors.centerIn: parent
                width: nameBox.height
                rotation: 90
                text: tile.name
                color: tile.hovered ? tile.fgColor : tile.mutedColor
                font.family: tile.fontFamily
                font.pixelSize: 13
                font.bold: true
                font.letterSpacing: 0.5
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter

                Behavior on color { ColorAnimation { duration: 150 } }
            }
        }
    }
}
