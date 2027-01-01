pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.services
import "../common"
import "../host"
import "../common/lib/BarStyle.js" as BarStyle
import qs.services.bar
import qs.ui.containers

// Pure atomic hover-pill widget host. Gestures are owned by BarCapsule's
// unified 9-gesture pointer host (4-layer inheritance); this item focuses on
// rendering icon/ring/pill/customImage/customLabel cleanly.
Item {
    id: root

    required property string widgetId
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property bool showTooltip: true
    property bool interactive: true
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    readonly property bool isMaterial: BarStyle.isTinted(root.barAxes)

    property string icon: ""
    property real iconFill: 0
    property string text: ""
    property string suffix: ""
    property string tooltipText: ""
    property bool activeTint: false
    property bool widgetVisible: true
    property string defaultDisplayMode: "onhover"
    property string fontFamily: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)

    property bool showIcon: true
    property string visualization: "value"
    property real progressValue: 0

    readonly property string configuredDisplayMode: String(BarWidgetDefaults.option(root.widgetId, root.widgetEntry, "displayMode") || root.defaultDisplayMode)
    readonly property string configuredIcon: String(BarWidgetDefaults.option(root.widgetId, root.widgetEntry, "iconName") || "")
    readonly property string glyphPosition: String(BarWidgetDefaults.option(root.widgetId, root.widgetEntry, "glyphPosition") || "before")
    readonly property int peekDelayMs: Math.max(0, Number(BarWidgetDefaults.option(root.widgetId, root.widgetEntry, "peekDelayMs") ?? 0))
    readonly property bool isRingMode: root.visualization === "ring"
    readonly property bool isIconOnlyMode: root.visualization === "iconOnly"
    readonly property string effectiveIcon: root.showIcon ? (root.configuredIcon !== "" ? root.configuredIcon : root.icon) : ""
    readonly property string effectiveDisplayMode: root.isIconOnlyMode ? "alwaysHide" : root.configuredDisplayMode
    readonly property bool barWidgetVisible: root.widgetVisible
    readonly property bool hasContent: root.widgetVisible && (root.isRingMode || pill.hasIcon || pill.revealed)
    readonly property bool circularWhenCompact: root.isRingMode ? true : pill.circularWhenCompact

    default property alias badgeOverlay: badgeSlot.data

    readonly property color resolvedIconInk: (!root.isMaterial && root.activeTint && !root.iconColorOverridden) ? M3Tokens.color.m3primary : (root.iconColorOverridden ? root.iconColor : root.contentColor)
    readonly property color resolvedTextInk: (!root.isMaterial && root.activeTint && !root.contentColorOverridden) ? M3Tokens.color.m3primary : root.contentColor

    visible: root.widgetVisible
    implicitWidth: !root.widgetVisible ? 0 : (root.isRingMode ? ringHolder.implicitWidth : pill.implicitWidth)
    implicitHeight: !root.widgetVisible ? 0 : (root.isRingMode ? ringHolder.implicitHeight : pill.implicitHeight)

    Item {
        id: ringHolder
        visible: root.isRingMode
        anchors.centerIn: parent
        implicitWidth: 20
        implicitHeight: 20

        ClippedOutlineCircularProgress {
            anchors.centerIn: parent
            lineWidth: M3Tokens.dp(2)
            value: Math.max(0, Math.min(1, root.progressValue))
            implicitSize: 20
            colPrimary: root.activeTint ? Appearance.colors.colError : root.resolvedIconInk
            enableAnimation: false

            MaterialSymbol {
                anchors.centerIn: parent
                text: root.configuredIcon !== "" ? root.configuredIcon : root.icon
                iconSize: 12 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
                fill: 1
                color: root.resolvedIconInk
            }
        }

        HoverHandler {
            id: ringHover
        }

        PopupToolTip {
            text: root.tooltipText
            extraVisibleCondition: root.showTooltip && root.isRingMode && ringHover.hovered && root.tooltipText !== ""
        }
    }

    BarHoverPill {
        id: pill
        visible: !root.isRingMode
        anchors.centerIn: parent
        widgetEntry: root.widgetEntry
        widgetBar: root.widgetBar
        vertical: root.vertical
        icon: root.effectiveIcon
        iconFill: root.iconFill
        iconPosition: root.glyphPosition
        peekDelayMs: root.peekDelayMs
        text: root.text
        suffix: root.suffix
        tooltipText: root.tooltipText
        showTooltip: root.showTooltip
        displayMode: root.effectiveDisplayMode
        fontFamily: root.fontFamily
        iconColor: root.resolvedIconInk
        textColor: root.resolvedTextInk

        Item {
            id: badgeSlot
            anchors.fill: parent
        }
    }
}
