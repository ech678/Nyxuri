pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "lib/WallpaperSource.js" as Impl

// Thin singleton facade over lib/WallpaperSource.js so deep plugin views import via
// module namespace instead of deep relative paths.
Singleton {
    id: root
    readonly property var prefix: Impl.prefix
    function finiteRange(value, min, max) { return Impl.finiteRange(value, min, max); }
    function normalizePalette(value) { return Impl.normalizePalette(value); }
    function encode(value) { return Impl.encode(value); }
    function decode(source) { return Impl.decode(source); }
    function localPath(source) { return Impl.localPath(source); }
    function kind(source) { return Impl.kind(source); }
    function isImage(source) { return Impl.isImage(source); }
    function isSolid(source) { return Impl.isSolid(source); }
    function primary(source) { return Impl.primary(source); }
    function supported(source, backend) { return Impl.supported(source, backend); }
}
