pragma Singleton

import QtQuick
import Quickshell

// The pages of Settings: its sidebar, and the launcher's search in the shell, which no
// longer holds Settings itself (settings.qml runs it as its own process).
Singleton {
    readonly property var list: [
        { id: "colors", words: "theme accent color colour dark light tint folder icons", about: "Accent, darkness and how much color", name: "Colors", icon: "󰏘" },
        { id: "appearance", words: "corners animation blur shadow border opacity grain", about: "Shape, effects and motion", name: "Appearance", icon: "󰠱" },
        { id: "island", words: "edge notch floating launcher moments top bottom", about: "Position, shape and moments", name: "Island", icon: "󰕰" },
        { id: "wallpaper", words: "background picture wallhaven bing download search find online", about: "Pick the desktop background", name: "Wallpaper", icon: "󰸉" },
        { id: "webapps", words: "website pwa", about: "Websites that run as apps", name: "Web Apps", icon: "󰖟" },
        { id: "apps", words: "browser email terminal files", about: "Which app opens what", name: "Default Apps", icon: "󰀻" },
        { id: "display", words: "screen resolution", about: "Monitor resolution, scale and arrangement", name: "Display", icon: "󰍹" },
        { id: "input", words: "pointer trackpad layout", about: "Mouse, keyboard and touchpad", name: "Input", icon: "󰍽" },
        { id: "windows", words: "center", about: "Size and focus", name: "Windows", icon: "󰖲" },
        { id: "general", words: "lock idle night light screenshot", about: "Locking, night light, clock and more", name: "General", icon: "󰒓" }
    ]
}
