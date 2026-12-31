pragma Singleton

import QtQuick
import Quickshell
import "lib/ZenPalette.js" as Impl

// Thin singleton facade over lib/ZenPalette.js so deep plugin views import via
// module namespace instead of deep relative paths.
Singleton {
    id: root
    readonly property var presets: Impl.presets
    readonly property var swatches: Impl.swatches
    readonly property var harmonies: Impl.harmonies
    function algorithms(count) { return Impl.algorithms(count); }
    function clamp(value, low, high) { return Impl.clamp(value, low, high); }
    function copy(state) { return Impl.copy(state); }
    function initial() { return Impl.initial(); }
    function positions(state) { return Impl.positions(state); }
    function move(state, x, y, index) { return Impl.move(state, x, y, index); }
    function resize(state, count) { return Impl.resize(state, count); }
    function remove(state, index) { return Impl.remove(state, index); }
    function preset(index, state) { return Impl.preset(index, state); }
    function hueToRgb(p, q, t) { return Impl.hueToRgb(p, q, t); }
    function hslToRgb(h, s, l) { return Impl.hslToRgb(h, s, l); }
    function colorAt(point, state) { return Impl.colorAt(point, state); }
    function colors(state) { return Impl.colors(state); }
    function hex(rgb) { return Impl.hex(rgb); }
    function primary(state) { return Impl.primary(state); }
    function fromHex(value, state) { return Impl.fromHex(value, state); }
}
