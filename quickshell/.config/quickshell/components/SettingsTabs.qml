pragma Singleton

import QtQuick
import Quickshell

// The pages of Settings: its sidebar, and the launcher's search in the shell, which no
// longer holds Settings itself (settings.qml runs it as its own process).
Singleton {
    // How wide Settings is: the shell grows the hub's frame by this much, and Settings draws there.
    readonly property int panelWidth: 780
    readonly property var list: [
        { id: "colors", words: "theme accent color colour dark light tint folder icons", about: "Accent, darkness and how much color", name: "Colors", icon: "󰏘" },
        { id: "appearance", words: "corners animation blur shadow border opacity grain", about: "Shape, effects and motion", name: "Appearance", icon: "󰠱" },
        { id: "layout", words: "preset side bar tab frame arrangement", about: "How the desktop is arranged", name: "Layout", icon: "󰕰" },
        { id: "wallpaper", words: "background picture wallhaven bing download search find online", about: "Pick the desktop background", name: "Wallpaper", icon: "󰸉" },
        { id: "webapps", words: "website pwa", about: "Websites that run as apps", name: "Web Apps", icon: "󰖟" },
        { id: "apps", words: "browser email terminal files", about: "Which app opens what", name: "Default Apps", icon: "󰀻" },
        { id: "display", words: "screen resolution", about: "Monitor resolution, scale and arrangement", name: "Display", icon: "󰍹" },
        { id: "input", words: "pointer trackpad layout", about: "Mouse, keyboard and touchpad", name: "Input", icon: "󰍽" },
        { id: "windows", words: "gaps center", about: "Spacing, size and focus", name: "Windows", icon: "󰖲" },
        { id: "general", words: "lock idle night light screenshot", about: "Locking, night light, clock and more", name: "General", icon: "󰒓" }
    ]
}
