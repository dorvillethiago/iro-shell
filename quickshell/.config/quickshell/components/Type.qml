pragma Singleton

import QtQuick
import Quickshell

// The text roles used in Settings. Change the family here to change it everywhere.
Singleton {
    readonly property string family: "JetBrainsMono Nerd Font"
    readonly property int title: 16      // page title, bold
    readonly property int heading: 13    // section title, bold
    readonly property int body: 12       // options, names, buttons, inputs
    readonly property int caption: 11    // descriptions and hints, muted
    readonly property int badge: 10      // pills, bold
    readonly property int icon: 15       // standalone icons
}
