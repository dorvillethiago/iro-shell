pragma Singleton
import QtQuick
import Quickshell

// The control of Settings the keys are on (KeyNav moves it): its MouseArea or TextInput. Shared,
// so a card can show what it shows under the pointer while the keys are on it.
Singleton {
    property Item target: null
    property bool shown: false     // the ring; hidden once the pointer moves

    function within(item: Item): bool {
        if (!shown) return false;
        for (let i = target; i; i = i.parent)
            if (i === item) return true;
        return false;
    }
}
