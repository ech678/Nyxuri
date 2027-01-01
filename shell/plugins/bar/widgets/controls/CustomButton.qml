// Fork & Trim: noctalia-legacy-v4 Modules/Bar/Widgets/CustomButton.qml
// SPDX-License-Identifier: MIT
//
// Supports custom icon or local image (+ colorize), customLabel / telemetry
// argv polling, hideMode, and non-interactive text display (replaces Noctalia
// `text` widget with zero extra widget ID). Gestures owned by BarCapsule.

import QtQuick
import qs.commons
import qs.services
import qs.services.bar
import "../../common"

Item {
    id: root

    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property bool showTooltip: true
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"

    readonly property string iconName: String(BarWidgetDefaults.option("customButton", root.widgetEntry, "icon") || "terminal")
    readonly property bool showGlyph: BarWidgetDefaults.option("customButton", root.widgetEntry, "showGlyph") !== false
    readonly property string customLabel: String(BarWidgetDefaults.option("customButton", root.widgetEntry, "customLabel") || "")
    readonly property string customImage: String(BarWidgetDefaults.option("customButton", root.widgetEntry, "customImage") || "")
    readonly property bool customImageColorize: BarWidgetDefaults.option("customButton", root.widgetEntry, "customImageColorize") === true
    readonly property string staticText: String(BarWidgetDefaults.option("customButton", root.widgetEntry, "textCollapse") || "")
    readonly property string hideMode: String(BarWidgetDefaults.option("customButton", root.widgetEntry, "hideMode") || "alwaysExpanded")
    readonly property int maxTextLength: Math.max(4, Number(BarWidgetDefaults.option("customButton", root.widgetEntry, "maxTextLength") ?? 16))
    readonly property int textIntervalMs: Math.max(0, Number(BarWidgetDefaults.option("customButton", root.widgetEntry, "textIntervalMs") ?? 5000))
    readonly property bool parseJson: BarWidgetDefaults.option("customButton", root.widgetEntry, "parseJson") === true
    readonly property string textKey: String(BarWidgetDefaults.option("customButton", root.widgetEntry, "textKey") || "text")
    readonly property var textCommand: normalizedArgv(BarWidgetDefaults.option("customButton", root.widgetEntry, "textCommand"))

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

    readonly property string resolvedText: root.customLabel !== "" ? root.customLabel : (root.textCommand.length > 0 ? root.dynamicText : root.staticText)
    readonly property string resolvedImageSource: {
        const p = root.customImage.trim();
        if (!p)
            return "";
        if (p.indexOf("file://") === 0)
            return p;
        return "file://" + (p.indexOf("~/") === 0 ? (Paths.home + p.slice(1)) : p);
    }
    readonly property bool barWidgetVisible: root.hideMode !== "hideWhenEmpty" || root.resolvedText !== "" || (root.showGlyph && (root.iconName !== "" || root.resolvedImageSource !== ""))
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
    implicitWidth: !root.barWidgetVisible ? 0 : (root.vertical ? PersonalizationConfig.resolvedBarThickness(root.barAxes) : Math.max(20, pill.implicitWidth))
    implicitHeight: !root.barWidgetVisible ? 0 : (root.vertical ? Math.max(20, pill.implicitHeight) : PersonalizationConfig.resolvedBarThickness(root.barAxes))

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
        icon: root.resolvedImageSource === "" ? root.iconName : "image"
        text: root.resolvedText
        tooltipText: root.dynamicTooltip !== "" ? root.dynamicTooltip : root.resolvedText
        showTooltip: root.showTooltip
        iconColor: root.resolvedImageSource !== "" ? "transparent" : (root.iconColorOverridden ? root.iconColor : root.contentColor)
        textColor: root.contentColor

        Image {
            id: customImg
            visible: root.showGlyph && root.resolvedImageSource !== ""
            anchors.fill: parent
            source: root.resolvedImageSource
            sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
            asynchronous: true
            cache: false
            fillMode: Image.PreserveAspectFit

            Colorizer {
                visible: root.customImageColorize && customImg.status === Image.Ready
                source: customImg
                colorizationColor: root.iconColorOverridden ? root.iconColor : root.contentColor
                anchors.fill: customImg
            }
        }
    }
}
