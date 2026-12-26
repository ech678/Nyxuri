import QtQuick
import qs.services
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.commons.i18n
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"

WidgetPanel {
    id: root

    property string roleId: "quicksettings"
    title: I18n.tr("Night Mode")
    icon: "nightlight"
    showBackButton: true
    backAction: () => WidgetState.setSidebarView(root.roleId, SidebarPolicy.defaultView(root.roleId))

    GammaControlPage {
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentPadding: 0
        searchAnchorsEnabled: false
        maskCornerRadius: 20
    }
}
