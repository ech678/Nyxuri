import QtQuick
import qs.commons
import qs.services
import qs.ui
import "../../common"
import qs.services.bar
import qs.ui.effects

// Pure power button supporting customImage + colorize + customLabel + showGlyph
// plus end4's scalloped "cookie" style. Gestures owned by BarCapsule.
Item {
    id: root

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: false

    readonly property string powerStyle: String(BarWidgetDefaults.option("powerButton", root.widgetEntry, "style") || "icon")
    readonly property string configuredIcon: String(BarWidgetDefaults.option("powerButton", root.widgetEntry, "iconName") || "power_settings_new")
    readonly property bool showGlyph: BarWidgetDefaults.option("powerButton", root.widgetEntry, "showGlyph") !== false
    readonly property string customLabel: String(BarWidgetDefaults.option("powerButton", root.widgetEntry, "customLabel") || "")
    readonly property string customImage: String(BarWidgetDefaults.option("powerButton", root.widgetEntry, "customImage") || "")
    readonly property bool customImageColorize: BarWidgetDefaults.option("powerButton", root.widgetEntry, "customImageColorize") === true
    readonly property bool isCookie: root.powerStyle === "cookie"
    readonly property bool circularWhenCompact: !root.isCookie && root.customLabel === ""
    readonly property real barCross: PersonalizationConfig.resolvedBarThickness(root.barAxes)
    readonly property real capsuleFraction: Math.max(0.1, Math.min(1.0, Number(root.barAxes ? root.barAxes.capsuleThickness : 0.78)))
    readonly property real maxBadgeCross: Math.max(18, Math.round(root.barCross * root.capsuleFraction))
    readonly property real cookieSize: Math.min(root.maxBadgeCross, Math.max(22, Math.round(Appearance.sizes.barPowerButtonSize * BarScale.iconFor(root.widgetBar, root.widgetEntry))))
    readonly property real glyphPx: Math.round(18 * BarScale.iconFor(root.widgetBar, root.widgetEntry))
    readonly property string resolvedImageSource: {
        const p = root.customImage.trim();
        if (!p)
            return "";
        if (p.indexOf("file://") === 0)
            return p;
        return "file://" + (p.indexOf("~/") === 0 ? (Paths.home + p.slice(1)) : p);
    }

    implicitWidth: root.isCookie ? root.cookieSize : Math.ceil(plainRow.implicitWidth)
    implicitHeight: root.isCookie ? root.cookieSize : Math.ceil(plainRow.implicitHeight)

    HoverHandler {
        id: cookieHover
        enabled: root.isCookie
    }

    Row {
        id: plainRow
        visible: !root.isCookie
        anchors.centerIn: parent
        spacing: (root.showGlyph && root.customLabel !== "") ? 4 : 0

        Image {
            id: img
            visible: root.showGlyph && root.resolvedImageSource !== ""
            width: root.glyphPx
            height: root.glyphPx
            source: root.resolvedImageSource
            sourceSize.width: root.glyphPx * 2
            sourceSize.height: root.glyphPx * 2
            asynchronous: true
            cache: false
            fillMode: Image.PreserveAspectFit
            anchors.verticalCenter: parent.verticalCenter

            Colorizer {
                visible: root.customImageColorize && img.status === Image.Ready
                source: img
                colorizationColor: root.iconColorOverridden ? root.iconColor : root.contentColor
                anchors.fill: img
            }
        }

        MaterialSymbol {
            visible: root.showGlyph && root.resolvedImageSource === ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.configuredIcon
            iconSize: root.glyphPx
            color: root.iconColorOverridden ? root.iconColor : root.contentColor
        }

        StyledText {
            visible: root.customLabel !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.customLabel
            font.pixelSize: M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
            font.family: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
            font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)
            color: root.contentColor
        }
    }

    Item {
        visible: root.isCookie
        anchors.fill: parent

        MaterialShapeCanvas {
            anchors.fill: parent
            shape: MaterialShapeCanvas.Shape.Cookie12Sided
            color: cookieHover.hovered ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colLayer1Hover, 0.87) : Appearance.colors.colPrimary
        }

        MaterialSymbol {
            visible: root.showGlyph
            anchors.centerIn: parent
            text: root.configuredIcon
            iconSize: Math.round(root.cookieSize * 0.56)
            color: root.iconColorOverridden ? root.iconColor : Appearance.colors.colOnPrimary
        }
    }
}
