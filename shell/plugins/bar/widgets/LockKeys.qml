// Fork & Trim: noctalia-legacy-v4 Modules/Bar/Widgets/LockKeys.qml
// SPDX-License-Identifier: MIT
//
// Displays CapsLock and NumLock indicators driven by KeyboardIndicators.

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import "../common"
import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults

Item {
    id: root

    property string keyboardLeaseId: ""
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"

    readonly property bool showCapsLock: BarWidgetDefaults.option("lockKeys", root.widgetEntry, "showCapsLock")
    readonly property bool showNumLock: BarWidgetDefaults.option("lockKeys", root.widgetEntry, "showNumLock")
    readonly property bool hideWhenInactive: BarWidgetDefaults.option("lockKeys", root.widgetEntry, "hideWhenInactive")

    readonly property bool capsVisible: root.showCapsLock && (!root.hideWhenInactive || KeyboardIndicators.capsLock)
    readonly property bool numVisible: root.showNumLock && (!root.hideWhenInactive || KeyboardIndicators.numLock)
    readonly property bool barWidgetVisible: root.capsVisible || root.numVisible

    Component.onCompleted: {
        root.keyboardLeaseId = KeyboardIndicators.allocateLeaseId("bar.lockKeys");
        KeyboardIndicators.acquire(root.keyboardLeaseId);
    }
    Component.onDestruction: KeyboardIndicators.release(root.keyboardLeaseId)

    visible: root.barWidgetVisible
    implicitWidth: !root.barWidgetVisible ? 0 : (root.vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : lockFlow.implicitWidth + 6)
    implicitHeight: !root.barWidgetVisible ? 0 : (root.vertical ? lockFlow.implicitHeight + 6 : PersonalizationConfig.resolvedBarHeight(root.barAxes))

    Flow {
        id: lockFlow
        anchors.centerIn: parent
        flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: 4

        Rectangle {
            visible: root.capsVisible
            width: 24
            height: 24
            readonly property real customRadius: root.widgetEntry?.overrides?.radius !== undefined ? Number(root.widgetEntry.overrides.radius) : -1
            radius: customRadius >= 0 ? customRadius : Appearance.rounding.full
            color: KeyboardIndicators.capsLock ? Qt.alpha(Appearance.colors.colPrimary, 0.2) : "transparent"

            MaterialSymbol {
                anchors.centerIn: parent
                text: "keyboard_capslock"
                iconSize: 16 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                color: KeyboardIndicators.capsLock ? Appearance.colors.colPrimary : (root.iconColorOverridden ? root.iconColor : Qt.alpha(root.contentColor, 0.45))
            }
        }

        Rectangle {
            visible: root.numVisible
            width: 24
            height: 24
            readonly property real customRadius: root.widgetEntry?.overrides?.radius !== undefined ? Number(root.widgetEntry.overrides.radius) : -1
            radius: customRadius >= 0 ? customRadius : Appearance.rounding.full
            color: KeyboardIndicators.numLock ? Qt.alpha(Appearance.colors.colPrimary, 0.2) : "transparent"

            MaterialSymbol {
                anchors.centerIn: parent
                text: "dialpad"
                iconSize: 16 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                color: KeyboardIndicators.numLock ? Appearance.colors.colPrimary : (root.iconColorOverridden ? root.iconColor : Qt.alpha(root.contentColor, 0.45))
            }
        }
    }
}
