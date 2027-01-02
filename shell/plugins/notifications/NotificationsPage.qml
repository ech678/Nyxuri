pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

NexusPageBase {
    id: root

    title: SpotlightCatalog.title("notifications")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false

    readonly property var positionOptions: [
        {
            "label": I18n.tr("Top right"),
            "value": "top-right"
        },
        {
            "label": I18n.tr("Top left"),
            "value": "top-left"
        },
        {
            "label": I18n.tr("Top center"),
            "value": "top-center"
        },
        {
            "label": I18n.tr("Bottom right"),
            "value": "bottom-right"
        },
        {
            "label": I18n.tr("Bottom left"),
            "value": "bottom-left"
        },
        {
            "label": I18n.tr("Bottom center"),
            "value": "bottom-center"
        }
    ]

    readonly property bool popupsModified: PersonalizationConfig.notificationPosition !== "top-right"
        || PersonalizationConfig.notificationWidth !== 380
        || PersonalizationConfig.notificationTimeoutMs !== 5000
        || PersonalizationConfig.notificationOpacity >= 0
        || (CompositorDriver.supportsBlurRegions && !PersonalizationConfig.notificationBlurEnabled)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        // Live status & quick controls (uses existing services only).
        PreferenceHeader {
            first: true
            text: I18n.tr("Status & behavior")
        }

        PreferenceGroup {
            PreferenceToggle {
                icon: "notifications_paused"
                text: I18n.tr("Do not disturb")
                subtext: NotificationService.popupInhibited && !UiPreferences.dndEnabled ? I18n.tr("Popups are currently suppressed by fullscreen or sidebar") : I18n.tr("Mute popup banners while keeping notifications in history")
                checked: UiPreferences.dndEnabled
                onToggled: UiPreferences.setDndEnabled(checked)
            }

            PreferenceToggle {
                icon: "notifications_off"
                text: I18n.tr("Collapse empty notifications")
                subtext: I18n.tr("Shrink the notification area in Dashboard when there are no notifications")
                checked: PersonalizationConfig.collapseEmptyNotifications
                modified: PersonalizationConfig.collapseEmptyNotifications
                onToggled: PersonalizationConfig.setCollapseEmptyNotifications(checked)
                onResetRequested: PersonalizationConfig.setCollapseEmptyNotifications(false)
            }

            PreferenceInfo {
                icon: "history"
                label: I18n.tr("Notification history")
                subtext: I18n.tr("Maximum %1 stored notifications").arg(NotificationService.maxHistoryCount)
                value: I18n.tr("%1 saved").arg(NotificationService.list.length)
            }
        }

        // Popup geometry & timing
        PreferenceHeader {
            text: I18n.tr("Popups")
            showReset: root.popupsModified
            resetText: I18n.tr("Reset to default")
            onResetRequested: {
                PersonalizationConfig.setNotificationPosition("top-right");
                PersonalizationConfig.setNotificationWidth(380);
                PersonalizationConfig.setNotificationTimeoutMs(5000);
                PersonalizationConfig.setNotificationOpacity(-1, true);
                if (CompositorDriver.supportsBlurRegions)
                    PersonalizationConfig.setNotificationBlurEnabled(true);
            }
        }

        PreferenceGroup {
            PreferenceSelect {
                id: posSelect

                icon: "picture_in_picture_alt"
                label: I18n.tr("Screen position")
                model: root.positionOptions
                currentValue: PersonalizationConfig.notificationPosition
                inputRegionService: PopupInputRegionService
                modified: PersonalizationConfig.notificationPosition !== "top-right"
                onSelected: value => PersonalizationConfig.setNotificationPosition(String(value))
                onResetRequested: PersonalizationConfig.setNotificationPosition("top-right")

                SettingsSearchAnchor {
                    target: posSelect
                    anchorId: "notifications.section.popups"
                }
            }

            PreferenceSlider {
                icon: "width"
                label: I18n.tr("Popup width")
                valueLabel: Math.round(PersonalizationConfig.notificationWidth) + " px"
                value: PersonalizationConfig.notificationWidth
                from: 280
                to: 560
                stepSize: 10
                modified: PersonalizationConfig.notificationWidth !== 380
                onMoved: value => PersonalizationConfig.setNotificationWidth(Math.round(value))
                onResetRequested: PersonalizationConfig.setNotificationWidth(380)
            }

            PreferenceSlider {
                icon: "timer"
                label: I18n.tr("Popup timeout")
                valueLabel: Math.round(PersonalizationConfig.notificationTimeoutMs / 1000) + " s"
                value: Math.round(PersonalizationConfig.notificationTimeoutMs / 1000)
                from: 1
                to: 30
                stepSize: 1
                modified: PersonalizationConfig.notificationTimeoutMs !== 5000
                onMoved: value => PersonalizationConfig.setNotificationTimeoutMs(Math.round(value) * 1000)
                onResetRequested: PersonalizationConfig.setNotificationTimeoutMs(5000)
            }

            PreferenceToggle {
                icon: "opacity"
                text: I18n.tr("Follow theme opacity")
                checked: PersonalizationConfig.notificationOpacity < 0
                modified: PersonalizationConfig.notificationOpacity >= 0
                onToggled: checked => PersonalizationConfig.setNotificationOpacity(checked ? -1 : PersonalizationConfig.shellBackgroundOpacity, true)
                onResetRequested: PersonalizationConfig.setNotificationOpacity(-1, true)
            }

            PreferenceSlider {
                visible: PersonalizationConfig.notificationOpacity >= 0
                icon: "tonality"
                label: I18n.tr("Popup opacity")
                valueLabel: Math.round(Math.max(0, PersonalizationConfig.notificationOpacity) * 100) + " %"
                value: Math.round(Math.max(0, PersonalizationConfig.notificationOpacity) * 100)
                from: 0
                to: 100
                stepSize: 5
                modified: PersonalizationConfig.notificationOpacity >= 0
                onMoved: value => PersonalizationConfig.setNotificationOpacity(Math.round(value) / 100, false)
                onCommitted: value => PersonalizationConfig.setNotificationOpacity(Math.round(value) / 100, true)
                onResetRequested: PersonalizationConfig.setNotificationOpacity(-1, true)
            }

            PreferenceToggle {
                visible: CompositorDriver.supportsBlurRegions
                icon: "blur_on"
                text: I18n.tr("Background blur")
                subtext: BlurService.enabled ? "" : I18n.tr("Enable background blur in Theme first")
                enabled: BlurService.enabled
                checked: PersonalizationConfig.notificationBlurEnabled
                modified: !PersonalizationConfig.notificationBlurEnabled
                onToggled: PersonalizationConfig.setNotificationBlurEnabled(checked)
                onResetRequested: PersonalizationConfig.setNotificationBlurEnabled(true)
            }
        }
    }
}
