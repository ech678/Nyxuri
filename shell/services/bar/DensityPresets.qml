pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "DensityPresets.js" as Impl

// Thin singleton facade over DensityPresets.js so deep plugin views import via
// module namespace instead of deep relative paths.
Singleton {
    id: root
    readonly property var levels: Impl.LEVELS
    readonly property var presets: Impl.PRESETS
    function value(surface, key, density) { return Impl.value(surface, key, density); }
    function values(surface, density) { return Impl.values(surface, density); }
    function currentLevel(surface, axes) { return Impl.currentLevel(surface, axes); }
    function transition(config, surface, from, to) { return Impl.transition(config, surface, from, to); }
}
