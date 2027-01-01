import QtQuick
import qs.commons
import qs.services
import qs.ui
import "../../common"
import qs.services.bar

// Pure launcher button supporting customImage + colorize + customLabel + showGlyph.
// Gestures are owned by BarCapsule's unified 9-gesture pointer host.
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

    readonly property string iconName: String(BarWidgetDefaults.option("launcherButton", root.widgetEntry, "iconName") || "search")
    readonly property bool showGlyph: BarWidgetDefaults.option("launcherButton", root.widgetEntry, "showGlyph") !== false
    readonly property string customLabel: String(BarWidgetDefaults.option("launcherButton", root.widgetEntry, "customLabel") || "")
    readonly property string customImage: String(BarWidgetDefaults.option("launcherButton", root.widgetEntry, "customImage") || "")
    readonly property bool customImageColorize: BarWidgetDefaults.option("launcherButton", root.widgetEntry, "customImageColorize") === true
    readonly property bool usePrimaryColor: BarWidgetDefaults.option("launcherButton", root.widgetEntry, "usePrimaryColor") === true
    readonly property bool circularWhenCompact: root.customLabel === ""
    readonly property real glyphPx: Math.round(18 * BarScale.iconFor(root.widgetBar, root.widgetEntry))
    readonly property color resolvedInk: root.iconColorOverridden ? root.iconColor : (root.usePrimaryColor && !root.contentColorOverridden ? Appearance.colors.colPrimary : root.contentColor)
    readonly property string resolvedImageSource: {
        const p = root.customImage.trim();
        if (!p)
            return "";
        if (p.indexOf("file://") === 0)
            return p;
        return "file://" + (p.indexOf("~/") === 0 ? (Paths.home + p.slice(1)) : p);
    }

    implicitWidth: Math.ceil(row.implicitWidth)
    implicitHeight: Math.ceil(row.implicitHeight)

    Row {
        id: row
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
                colorizationColor: root.resolvedInk
                anchors.fill: img
            }
        }

        MaterialSymbol {
            id: iconSymbol
            visible: root.showGlyph && root.resolvedImageSource === ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.iconName
            iconSize: root.glyphPx
            color: root.resolvedInk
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
}
