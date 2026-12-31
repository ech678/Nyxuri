import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.system
import qs.ui
import "../../common"
import "../../../../services/bar/BarWidgetDefaults.js" as BarWidgetDefaults

MouseArea {
    id: root

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: false

    readonly property string configuredDisplayMode: String(BarWidgetDefaults.option("networkSpeed", root.widgetEntry, "displayMode") || "always")
    readonly property bool showIcon: BarWidgetDefaults.option("networkSpeed", root.widgetEntry, "showIcon") !== false
    readonly property string configuredIcon: String(BarWidgetDefaults.option("networkSpeed", root.widgetEntry, "iconName") || "")
    readonly property bool compactCollapsed: root.configuredDisplayMode === "alwaysHide" || (root.configuredDisplayMode === "onhover" && !root.containsMouse)
    readonly property bool circularWhenCompact: root.compactCollapsed
    readonly property bool hasRightAction: String(BarWidgetDefaults.option("networkSpeed", root.widgetEntry, "rightClickAction") || "none") !== "none"
    readonly property bool consumesRightClick: root.hasRightAction

    property real downloadBytesPerSecond: SystemMonitorService.network?.downloadBytesPerSecond ?? 0
    property real uploadBytesPerSecond: SystemMonitorService.network?.uploadBytesPerSecond ?? 0
    property real downloadedBytes: SystemMonitorService.network?.receivedBytes ?? 0
    property real uploadedBytes: SystemMonitorService.network?.transmittedBytes ?? 0

    Component.onCompleted: SystemMonitorService.setConsumerModules("bar-network-speed", ["network"])
    Component.onDestruction: SystemMonitorService.clearConsumer("bar-network-speed")

    implicitWidth: root.vertical ? Math.max(24, (root.compactCollapsed ? compactSym.implicitWidth : speedColumn.implicitWidth)) : (root.compactCollapsed ? compactSym.implicitWidth : speedColumn.implicitWidth)
    implicitHeight: root.vertical ? (root.compactCollapsed ? compactSym.implicitHeight : speedColumn.implicitHeight) : Math.max(20, root.compactCollapsed ? compactSym.implicitHeight : speedColumn.implicitHeight)

    readonly property bool clickForDetails: !root.barAxes.hoverPopouts
    hoverEnabled: true
    acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)

    onClicked: mouse => {
        if (BarWidgetActions.dispatchMouse("networkSpeed", root.widgetEntry, mouse.button))
            return;
        if (mouse.button === Qt.LeftButton && root.clickForDetails)
            networkPopup.active = !networkPopup.active;
    }

    function formatRate(rate, compact) {
        const units = compact ? ["B", "K", "M", "G"] : ["B/s", "KB/s", "MB/s", "GB/s"];
        let value = Math.max(0, Number(rate) || 0);
        let unitIndex = 0;
        while (value >= 1024 && unitIndex < units.length - 1) {
            value /= 1024;
            unitIndex++;
        }
        const precision = unitIndex > 0 && value < 100 ? 1 : 0;
        return value.toFixed(precision) + (compact ? "" : " ") + units[unitIndex];
    }

    TextMetrics {
        id: maxRateMetrics
        font.pixelSize: NexusStyle.font.labelSmall * BarScale.fontFor(root.widgetBar, root.widgetEntry)
        font.family: Appearance.font.monospace
        text: root.vertical ? "888K" : "88.8 MB/s"
    }

    MaterialSymbol {
        id: compactSym
        visible: root.compactCollapsed
        anchors.centerIn: parent
        text: root.configuredIcon !== "" ? root.configuredIcon : "speed"
        iconSize: 16 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
        color: root.iconColorOverridden ? root.iconColor : root.contentColor
    }

    component SpeedLine: RowLayout {
        id: speedLine
        required property string iconName
        required property real rate
        required property color accentColor
        readonly property string rateText: root.formatRate(rate, root.vertical)

        Layout.fillWidth: true
        spacing: 2

        MaterialSymbol {
            visible: root.showIcon
            text: speedLine.iconName
            iconSize: (root.vertical ? NexusStyle.font.labelSmall : NexusStyle.font.bodySmall) * BarScale.iconFor(root.widgetBar, root.widgetEntry)
            fill: 1
            color: root.iconColorOverridden ? root.iconColor : speedLine.accentColor
            Layout.alignment: Qt.AlignVCenter
        }

        StyledText {
            Layout.preferredWidth: maxRateMetrics.width
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            text: speedLine.rateText
            font.pixelSize: NexusStyle.font.labelSmall * BarScale.fontFor(root.widgetBar, root.widgetEntry)
            font.family: Appearance.font.monospace
            font.features: ({
                    tnum: 1
                })
            color: root.contentColor
            Layout.alignment: Qt.AlignVCenter
        }
    }

    ColumnLayout {
        id: speedColumn
        visible: !root.compactCollapsed
        anchors.centerIn: parent
        spacing: -3

        SpeedLine {
            iconName: "arrow_upward"
            rate: root.uploadBytesPerSecond
            accentColor: Appearance.colors.colTertiary
        }

        SpeedLine {
            iconName: "arrow_downward"
            rate: root.downloadBytesPerSecond
            accentColor: Appearance.colors.colPrimary
        }
    }

    NetworkSpeedPopup {
        id: networkPopup
        widgetBar: root.widgetBar
        hoverTarget: root
        hoverActivates: !root.clickForDetails
        closeOnOutsideClick: root.clickForDetails
        onRequestClose: active = false
        downloadSpeed: root.downloadBytesPerSecond
        uploadSpeed: root.uploadBytesPerSecond
        downloadedBytes: root.downloadedBytes
        uploadedBytes: root.uploadedBytes
    }
}
