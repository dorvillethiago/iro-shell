import QtQuick
import ".."

// A line of text under a card's title.
Text {
    required property NetworkPopover page
    width: parent?.width ?? 0
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    font.family: Type.sans
    font.pixelSize: Type.caption
    color: page.mutedColor
}
