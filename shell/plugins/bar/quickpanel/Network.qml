import QtQuick
import qs.services
import qs.commons
import qs.ui
import qs.commons.i18n

BarLabelButton {
    id: root
    barEdge: PersonalizationConfig.barPosition

    property var screen: null
    readonly property bool active: WidgetState.quickSettingsOpen && WidgetState.quickSettingsView
                                   === "network"
    tooltipText: NetworkService.connected ? ((NetworkService.activeConnection || I18n.tr(
                                                  "Network connected")) + I18n.tr(
                                                 "\nClick to open network settings")) : I18n.tr(
                                                "Network disconnected\nClick to open network settings")
    readonly property string networkIcon: NetworkService.wifiMaterialSymbol

    function toggleNetworkView() {
        if (root.screen && root.screen.name)
            WidgetState.quickSettingsScreenName = root.screen.name;

        if (root.active) {
            WidgetState.quickSettingsOpen = false;
        } else {
            WidgetState.quickSettingsView = "network";
            WidgetState.quickSettingsOpen = true;
        }
    }

    iconName: root.networkIcon
    label: NetworkService.connected ? NetworkService.activeConnection : ""
    showLabel: PersonalizationConfig.barShowNames
    selected: root.active
    onClicked: root.toggleNetworkView()
}
