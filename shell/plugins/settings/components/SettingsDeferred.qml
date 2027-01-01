pragma ComponentBehavior: Bound

import QtQuick
import qs.commons

// Deferred settings section card (adapted from dux-shell SettingsDeferred.qml).
// Reserves estimatedHeight to prevent scrollbar jumps while incubating its
// content asynchronously after page transitions settle. Supports unbuild() for
// incremental teardown and forceBuild() for deep-link search hits.
Item {
    id: root

    property Component sourceComponent: null
    property url source: ""
    property real estimatedHeight: M3Tokens.dp(120)
    property bool built: false
    property bool eager: false
    property bool asynchronous: true

    readonly property var item: loader.item
    readonly property bool ready: loader.status === Loader.Ready && loader.item !== null
    readonly property bool active: root.eager || root.built

    signal loaded

    function build(): void {
        root.built = true;
    }

    function forceBuild(): void {
        root.asynchronous = false;
        root.built = true;
    }

    function unbuild(): void {
        root.built = false;
    }

    implicitHeight: loader.item ? loader.item.implicitHeight : root.estimatedHeight
    height: implicitHeight
    visible: root.active || root.estimatedHeight > 0

    Loader {
        id: loader

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        active: root.active && (root.sourceComponent !== null || root.source.toString().length > 0)
        asynchronous: root.asynchronous
        sourceComponent: root.sourceComponent
        source: root.sourceComponent === null ? root.source : ""
        onLoaded: root.loaded()
    }
}
