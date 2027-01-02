pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "BarWidgetDefaults.js" as Impl

// Thin singleton facade over BarWidgetDefaults.js so deep plugin views import via
// module namespace instead of deep relative paths.
Singleton {
    id: root
    readonly property var ids: Impl.IDS
    readonly property var containerIds: Impl.CONTAINER_IDS
    readonly property var defaults: Impl.DEFAULTS
    readonly property var globalDefaults: Impl.GLOBAL_DEFAULTS
    readonly property var singletonIds: Impl.SINGLETON_IDS
    readonly property var pluginNamespaceRe: Impl.PLUGIN_NAMESPACE_RE
    function setPluginSingletonIds(ids) { return Impl.setPluginSingletonIds(ids); }
    function isContainerId(id) { return Impl.isContainerId(id); }
    function isKnownId(id) { return Impl.isKnownId(id); }
    function option(widgetId, entry, key) { return Impl.option(widgetId, entry, key); }
    function workspaceNumberMap(style) { return Impl.workspaceNumberMap(style); }
}
