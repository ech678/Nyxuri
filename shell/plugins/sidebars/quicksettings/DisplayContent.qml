import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "../common"

WidgetPanel {
    id: root

    property bool foreground: false

    title: I18n.tr("Display")
    icon: "monitor"
    showBackButton: true
    backAction: () => WidgetState.quickSettingsView = "settings"

    headerTools: IconButton {
        controlSize: 40
        iconName: "open_in_new"
        iconSize: 20
        iconColor: Appearance.colors.colOnLayer2
        accessibleName: "打开主设置中的显示页面"
        hoverStateLayerColor: Appearance.colors.colLayer2Hover
        pressedStateLayerColor: Appearance.colors.colLayer2Active
        onClicked: {
            WidgetState.closeAllPopups();
            ActionGateway.requestSettingsOpen("display");
        }
    }

    SidebarFlickable {
        id: sidebarScroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: content.implicitHeight + sidebarScroll.contentTopInset

        DisplaySettingsBody {
            id: content
            y: sidebarScroll.contentTopInset
            width: parent.width
            compact: true
        }
    }
}
