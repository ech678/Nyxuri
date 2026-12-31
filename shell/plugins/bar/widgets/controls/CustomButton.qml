// Fork & Trim: noctalia-legacy-v4 Modules/Bar/Widgets/CustomButton.qml
// SPDX-License-Identifier: MIT
//
// Adapted cleanly for Nyxuri's argv-only execution rule (`ActionGateway` /
// `BarCustomCommandService.poll(token, argv)` — NEVER spawns `sh -c`):
// supports custom icon, optional command telemetry (`textExec` argv + optional
// JSON `textKey` + `textIntervalMs`), click/middle/right/wheel argv commands,
// and `hideMode`.

import QtQuick
import qs.commons
import qs.services
import qs.services.bar
import "../../common"
import "../../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults

Item {
    id: root

    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"

    readonly property string iconName: String(BarWidgetDefaults.option("customButton", root.widgetEntry, "icon") || "terminal")
    readonly property string staticText: String(BarWidgetDefaults.option("customButton", root.widgetEntry, "textCollapse") || "")
    readonly property string hideMode: String(BarWidgetDefaults.option("customButton", root.widgetEntry, "hideMode") || "alwaysExpanded")
    readonly property int maxTextLength: Math.max(4, Number(BarWidgetDefaults.option("customButton", root.widgetEntry, "maxTextLength") ?? 16))
    readonly property int textIntervalMs: Math.max(0, Number(BarWidgetDefaults.option("customButton", root.widgetEntry, "textIntervalMs") ?? 5000))
    readonly property bool parseJson: BarWidgetDefaults.option("customButton", root.widgetEntry, "parseJson") === true
    readonly property string textKey: String(BarWidgetDefaults.option("customButton", root.widgetEntry, "textKey") || "text")
    readonly property var textCommand: normalizedArgv(BarWidgetDefaults.option("customButton", root.widgetEntry, "textCommand"))
    readonly property var leftExec: normalizedArgv(BarWidgetDefaults.option("customButton", root.widgetEntry, "clickCommand"))
    readonly property var middleExec: normalizedArgv(BarWidgetDefaults.option("customButton", root.widgetEntry, "middleClickCommand"))
    readonly property var rightExec: normalizedArgv(BarWidgetDefaults.option("customButton", root.widgetEntry, "rightClickCommand"))
    readonly property var wheelUpExec: normalizedArgv(BarWidgetDefaults.option("customButton", root.widgetEntry, "wheelUpCommand"))
    readonly property var wheelDownExec: normalizedArgv(BarWidgetDefaults.option("customButton", root.widgetEntry, "wheelDownCommand"))
    readonly property bool hasRightAction: {
        const action = String(BarWidgetDefaults.option("customButton", root.widgetEntry, "rightClickAction") || "none");
        return action !== "none" && action !== "";
    }
    readonly property bool consumesRightClick: root.hasRightAction

    property string dynamicText: ""
    property string dynamicTooltip: ""
    property string telemetryToken: ""

    Component.onCompleted: root.telemetryToken = BarCustomCommandService.nextToken()

    function normalizedArgv(raw) {
        if (!Array.isArray(raw))
            return [];
        return raw.map(part => String(part || "").trim()).filter(part => part.length > 0);
    }

    function applyCommandOutput(rawOutput): void {
        const trimmed = String(rawOutput || "").trim();
        if (trimmed === "") {
            root.dynamicText = "";
            root.dynamicTooltip = "";
            return;
        }
        if (root.parseJson) {
            try {
                const obj = JSON.parse(trimmed);
                const val = obj && obj[root.textKey] !== undefined ? String(obj[root.textKey]) : "";
                root.dynamicText = val.slice(0, root.maxTextLength);
                root.dynamicTooltip = obj && obj.tooltip !== undefined ? String(obj.tooltip) : val;
                return;
            } catch (e) {
                console.warn("CustomButton: invalid JSON payload:", e);
            }
        }
        const firstLine = trimmed.split("\n")[0];
        root.dynamicText = firstLine.slice(0, root.maxTextLength);
        root.dynamicTooltip = trimmed;
    }

    readonly property string resolvedText: root.textCommand.length > 0 ? root.dynamicText : root.staticText
    readonly property bool barWidgetVisible: root.hideMode !== "hideWhenEmpty" || root.resolvedText !== "" || root.iconName !== ""
    readonly property string pillDisplayMode: {
        if (root.hideMode === "expandWithOutput")
            return root.resolvedText !== "" ? "always" : "onhover";
        if (root.hideMode === "alwaysShow")
            return "onhover";
        if (root.hideMode === "alwaysExpanded")
            return root.resolvedText !== "" ? "always" : "alwaysHide";
        return root.resolvedText !== "" ? "onhover" : "alwaysHide";
    }

    visible: root.barWidgetVisible
    implicitWidth: !root.barWidgetVisible ? 0 : (root.vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : Math.max(24, pill.implicitWidth))
    implicitHeight: !root.barWidgetVisible ? 0 : (root.vertical ? Math.max(24, pill.implicitHeight) : PersonalizationConfig.resolvedBarHeight(root.barAxes))

    Timer {
        interval: Math.max(1000, root.textIntervalMs)
        running: root.textCommand.length > 0 && root.textIntervalMs > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: BarCustomCommandService.poll(root.telemetryToken, root.textCommand)
    }

    Connections {
        target: BarCustomCommandService

        function onTelemetry(token, rawOutput) {
            if (token === root.telemetryToken)
                root.applyCommandOutput(rawOutput);
        }
    }

    BarHoverPill {
        id: pill
        anchors.centerIn: parent
        widgetEntry: root.widgetEntry
        widgetBar: root.widgetBar
        vertical: root.vertical
        displayMode: root.pillDisplayMode
        icon: root.iconName
        text: root.resolvedText
        tooltipText: root.dynamicTooltip !== "" ? root.dynamicTooltip : root.resolvedText
        iconColor: root.iconColorOverridden ? root.iconColor : root.contentColor
        textColor: root.contentColor
    }

    TapHandler {
        acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: (eventPoint, button) => {
            if (BarWidgetActions.dispatchMouse("customButton", root.widgetEntry, button))
                return;
            if (button === Qt.LeftButton && root.leftExec.length > 0)
                ActionGateway.execute(root.leftExec, "bar.customButton.left");
            else if (button === Qt.MiddleButton && root.middleExec.length > 0)
                ActionGateway.execute(root.middleExec, "bar.customButton.middle");
            else if (button === Qt.RightButton && root.rightExec.length > 0)
                ActionGateway.execute(root.rightExec, "bar.customButton.right");
            if (root.textCommand.length > 0)
                BarCustomCommandService.poll(root.telemetryToken, root.textCommand);
        }
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        enabled: root.wheelUpExec.length > 0 || root.wheelDownExec.length > 0
        onWheel: event => {
            const delta = event.angleDelta.y;
            if (delta > 0 && root.wheelUpExec.length > 0)
                ActionGateway.execute(root.wheelUpExec, "bar.customButton.wheelUp");
            else if (delta < 0 && root.wheelDownExec.length > 0)
                ActionGateway.execute(root.wheelDownExec, "bar.customButton.wheelDown");
            event.accepted = true;
        }
    }
}
