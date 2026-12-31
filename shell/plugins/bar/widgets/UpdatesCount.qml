import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import QtQuick
import QtQuick.Layouts
import "../common"
import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults

// Pure updates counter widget wired into full entry/scale/color/action protocol.
MouseArea {
    id: root

    property string updatesLeaseId: ""
    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"

    readonly property string configuredIcon: String(BarWidgetDefaults.option("updatesCount", root.widgetEntry, "iconName") || "")
    readonly property string configuredDisplayMode: String(BarWidgetDefaults.option("updatesCount", root.widgetEntry, "displayMode") || "always")
    readonly property bool hasUpdates: UpdatesService.count > 0
    readonly property bool showText: root.configuredDisplayMode !== "alwaysHide" && root.hasUpdates && (root.configuredDisplayMode === "always" || root.containsMouse)
    readonly property bool circularWhenCompact: !root.showText
    readonly property bool hasRightAction: String(BarWidgetDefaults.option("updatesCount", root.widgetEntry, "rightClickAction") || "none") !== "none"
    readonly property bool consumesRightClick: root.hasRightAction

    Component.onCompleted: {
        root.updatesLeaseId = UpdatesService.allocateLeaseId("bar.updatesCount");
        UpdatesService.acquire(root.updatesLeaseId);
    }
    Component.onDestruction: UpdatesService.release(root.updatesLeaseId)

    readonly property color resolvedInk: {
        if (root.iconColorOverridden)
            return root.iconColor;
        if (UpdatesService.updateStronglyAdvised)
            return M3Tokens.color.m3error;
        if (UpdatesService.updateAdvised)
            return M3Tokens.color.m3tertiary;
        return root.contentColor;
    }

    implicitWidth: root.vertical ? Math.max(24, contentGrid.implicitWidth) : contentGrid.implicitWidth
    implicitHeight: root.vertical ? contentGrid.implicitHeight : Math.max(20, contentGrid.implicitHeight)

    hoverEnabled: true
    acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)

    onClicked: mouse => {
        if (BarWidgetActions.dispatchMouse("updatesCount", root.widgetEntry, mouse.button))
            return;
        if (mouse.button === Qt.LeftButton) {
            UpdatesService.refresh();
            ActionGateway.execute(["notify-send", I18n.tr("Updates"), I18n.tr("Checking for updates..."), "-a", "Shell"], "bar.updates");
        }
    }

    GridLayout {
        id: contentGrid
        anchors.centerIn: parent
        columns: root.vertical ? 1 : 2
        rows: root.vertical ? 2 : 1
        rowSpacing: 2
        columnSpacing: 4

        MaterialSymbol {
            Layout.alignment: Qt.AlignCenter
            text: root.configuredIcon !== "" ? root.configuredIcon : "deployed_code_update"
            iconSize: 16 * BarScale.iconFor(root.widgetBar, root.widgetEntry)
            fill: root.hasUpdates ? 1 : 0
            color: root.resolvedInk
        }

        StyledText {
            visible: root.showText
            Layout.alignment: Qt.AlignCenter
            font.pixelSize: NexusStyle.font.bodySmall * BarScale.fontFor(root.widgetBar, root.widgetEntry)
            font.features: ({
                    tnum: 1
                })
            color: root.contentColorOverridden ? root.contentColor : root.resolvedInk
            text: String(UpdatesService.count)
        }
    }

    PopupToolTip {
        text: root.hasUpdates ? `${I18n.tr("Updates")}: ${UpdatesService.count}` : I18n.tr("System up to date")
        extraVisibleCondition: root.containsMouse
    }
}
