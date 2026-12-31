import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.services
import qs.services.system
import qs.commons.i18n
import "../../../commons/SidebarPolicy.js" as SidebarPolicy
import "../common"

// Lightweight Control Center subview for Keep Awake, Automatic Idle, and Battery status.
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

    footer: M3.Button {
        Layout.fillWidth: true
        visible: Boolean(panelRoot.powerHost)
        size: "s"
        variant: "tonal"
        icon: "bolt"
        text: I18n.tr("Power & idle settings")
        onClicked: {
            ActionGateway.requestHostSettings(panelRoot.powerHost);
            WidgetState.setSidebarOpen(panelRoot.roleId, false);
        }
    }

    SidebarFlickable {
        id: sidebarScroll
        maskCornerRadius: M3Tokens.shape.large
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
            spacing: 0

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: M3Tokens.spacing.small
                visible: Boolean(panelRoot.powerHost && panelRoot.powerHost.lastError.length > 0)
                tone: "error"
                message: panelRoot.powerHost ? panelRoot.powerHost.lastError : ""
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                Layout.bottomMargin: M3Tokens.spacing.small
                visible: !panelRoot.powerHost
                tone: "warning"
                message: I18n.tr("Power plugin (shell.power) is disabled; automatic idle behaviors are inactive.")
            }

            SectionLabel {
                first: true
                text: I18n.tr("Idle & wake")
            }

            SegmentedGroup {
                SettingsRow {
                    Layout.fillWidth: true
                    iconName: "coffee"
                    title: I18n.tr("Keep awake")
                    supportingText: IdleInhibitorService.isInhibited ? I18n.tr("Preventing automatic idle") : I18n.tr("Normal sleep")
                    highlighted: IdleInhibitorService.isInhibited
                    trailing: M3.Switch {
                        checked: IdleInhibitorService.isInhibited
                        accessibleName: I18n.tr("Keep awake")
                        onToggled: isChecked => IdleInhibitorService.setInhibited(isChecked)
                    }
                }

                SettingsRow {
                    Layout.fillWidth: true
                    visible: Boolean(panelRoot.powerHost)
                    iconName: "schedule"
                    title: I18n.tr("Automatic idle")
                    supportingText: panelRoot.powerHost && panelRoot.powerHost.idleSeconds > 0 ? I18n.tr("%1 s").arg(panelRoot.powerHost.idleSeconds) : I18n.tr("Active (0 s)")
                    trailing: M3.Switch {
                        checked: Boolean(panelRoot.powerHost && panelRoot.powerHost.enabled)
                        enabled: Boolean(panelRoot.powerHost)
                        accessibleName: I18n.tr("Automatic idle")
                        onToggled: isChecked => {
                            if (panelRoot.powerHost)
                                panelRoot.powerHost.setEnabled(isChecked);
                        }
                    }
                }
            }

            SectionLabel {
                visible: Battery.available
                text: I18n.tr("Battery")
            }

            SegmentedGroup {
                visible: Battery.available

                SettingsRow {
                    Layout.fillWidth: true
                    iconName: Battery.isCharging ? "battery_charging_full" : (Battery.isLowAndNotCharging ? "battery_alert" : "battery_std")
                    title: Math.round(Battery.percentage) + "%"
                    supportingText: Battery.isCharging ? I18n.tr("Charging") : (Battery.isLowAndNotCharging ? I18n.tr("Low battery") : I18n.tr("On battery"))
                }
            }

            // Bottom scroll clearance for rounded viewport mask
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: M3Tokens.dp(24)
            }
        }
    }
}
