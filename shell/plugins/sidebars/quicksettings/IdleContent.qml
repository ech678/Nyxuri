import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"
import qs.ui.legacy

// Lightweight QuickSettings subview for Keep Awake & Power status.
// Full idle dim and behaviors configuration lives in Settings -> Power (shell.power).
WidgetPanel {
    id: panelRoot

    property string roleId: "quicksettings"
    property bool foreground: false
    readonly property var powerHost: ActionGateway.powerHost
    property var _observedHost: null
    readonly property var _targetObservedHost: panelRoot.foreground ? panelRoot.powerHost : null

    function _syncStatusObserver() {
        const next = panelRoot._targetObservedHost;
        if (panelRoot._observedHost === next)
            return;
        if (panelRoot._observedHost && panelRoot._observedHost.releaseStatusObserver)
            panelRoot._observedHost.releaseStatusObserver();
        panelRoot._observedHost = next;
        if (next && next.acquireStatusObserver)
            next.acquireStatusObserver();
    }

    on_TargetObservedHostChanged: panelRoot._syncStatusObserver()
    Component.onCompleted: panelRoot._syncStatusObserver()
    Component.onDestruction: {
        if (panelRoot._observedHost && panelRoot._observedHost.releaseStatusObserver)
            panelRoot._observedHost.releaseStatusObserver();
        panelRoot._observedHost = null;
    }

    title: I18n.tr("Idle management")
    icon: "schedule"
    showBackButton: true
    backAction: () => WidgetState.setSidebarView(panelRoot.roleId, SidebarPolicy.defaultView(panelRoot.roleId))

    SidebarFlickable {
        id: sidebarScroll
        maskCornerRadius: 20
        maskTopCorners: true
        maskBottomCorners: true
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: width
        contentHeight: content.implicitHeight + sidebarScroll.contentTopInset

        ColumnLayout {
            id: content
            y: sidebarScroll.contentTopInset
            width: parent.width
            spacing: Metrics.spacingL

            InlineStatusBanner {
                Layout.topMargin: sidebarScroll.gapFor(0, 1)
                Layout.fillWidth: true
                visible: Boolean(panelRoot.powerHost && panelRoot.powerHost.lastError.length > 0)
                tone: "error"
                message: panelRoot.powerHost ? panelRoot.powerHost.lastError : ""
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                visible: !panelRoot.powerHost
                tone: "warning"
                message: I18n.tr("Power plugin (shell.power) is disabled; automatic idle behaviors are inactive.")
            }

            SettingsSection {
                pullExpansion: sidebarScroll.detailExpansion
                Layout.topMargin: sidebarScroll.gapFor(1, 1)
                Layout.fillWidth: true

                SettingsRow {
                    Layout.fillWidth: true
                    iconName: "coffee"
                    title: I18n.tr("Keep awake")
                    supportingText: IdleInhibitorService.isInhibited ? I18n.tr("Preventing automatic idle") : I18n.tr("Normal sleep")
                    trailing: StyledSwitch {
                        checked: IdleInhibitorService.isInhibited
                        Accessible.name: I18n.tr("Keep awake")
                        onToggled: IdleInhibitorService.setInhibited(checked)
                    }
                }

                SettingsRow {
                    Layout.fillWidth: true
                    visible: Boolean(panelRoot.powerHost)
                    iconName: "schedule"
                    title: I18n.tr("Automatic idle")
                    supportingText: panelRoot.powerHost && panelRoot.powerHost.idleSeconds > 0 ? I18n.tr("%1 s").arg(panelRoot.powerHost.idleSeconds) : I18n.tr("Active (0 s)")
                    trailing: StyledSwitch {
                        checked: Boolean(panelRoot.powerHost && panelRoot.powerHost.enabled)
                        enabled: Boolean(panelRoot.powerHost)
                        Accessible.name: I18n.tr("Automatic idle")
                        onToggled: if (panelRoot.powerHost)
                            panelRoot.powerHost.setEnabled(checked)
                    }
                }
            }

            SettingsSection {
                pullExpansion: sidebarScroll.detailExpansion
                Layout.fillWidth: true
                visible: Boolean(panelRoot.powerHost)

                SettingsActionRow {
                    Layout.fillWidth: true
                    iconName: "bolt"
                    text: I18n.tr("Power & idle settings")
                    description: I18n.tr("Configure idle dim, behaviors, and custom commands")
                    onClicked: {
                        ActionGateway.requestHostSettings(panelRoot.powerHost);
                        WidgetState.setSidebarOpen(panelRoot.roleId, false);
                    }
                }
            }
        }
    }
}
