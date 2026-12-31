pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.system
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Clock & Monitor tab: Digital/Cookie clock switcher (collapses all 9 analog
// dial options cleanly when Digital is selected, replacing the 600px dimmed
// wall) + System monitor hardware sources with aligned icons & unit subtext.
ColumnLayout {
    id: root

    readonly property bool cookieClockActive: UiPreferences.sidebarClockStyle === "cookie"
    readonly property var gpuOptions: buildGpuOptions()
    readonly property var capacityDiskOptions: buildCapacityDiskOptions()

    function gpuPciLabel(gpu) {
        const pciId = String(gpu.pciId || "");
        if (pciId !== "")
            return pciId;
        const id = String(gpu.id || "");
        return id.indexOf("pci:") === 0 ? id.slice(4) : id;
    }

    function buildGpuOptions() {
        const options = [
            {
                "value": "auto",
                "label": I18n.tr("Auto")
            }
        ];
        const names = ({});
        for (let index = 0; index < SystemMonitorService.gpus.length; index += 1) {
            const name = String(SystemMonitorService.gpus[index].name || I18n.tr("Graphics device"));
            names[name] = Number(names[name] || 0) + 1;
        }
        for (let index = 0; index < SystemMonitorService.gpus.length; index += 1) {
            const gpu = SystemMonitorService.gpus[index];
            const id = String(gpu.id || "");
            if (id === "")
                continue;
            const name = String(gpu.name || I18n.tr("Graphics device"));
            options.push({
                "value": id,
                "label": names[name] > 1 ? name + " · " + root.gpuPciLabel(gpu) : name
            });
        }
        const preferred = UiPreferences.systemMonitorGpuId;
        if (preferred !== "auto") {
            let found = false;
            for (let index = 1; index < options.length; index += 1) {
                if (options[index].value === preferred) {
                    found = true;
                    break;
                }
            }
            if (!found)
                options.push({
                    "value": preferred,
                    "label": preferred + " · " + I18n.tr("Currently unavailable")
                });
        }
        return options;
    }

    function buildCapacityDiskOptions() {
        const _lang = I18nService.language;
        const options = [
            {
                "value": "follow-io",
                "label": I18n.tr("Follow Disk I/O card")
            }
        ];
        for (let index = 0; index < SystemMonitorService.disks.length; index += 1) {
            const device = String(SystemMonitorService.disks[index].device || "");
            if (device !== "")
                options.push({
                    "value": device,
                    "label": device
                });
        }
        const preferred = UiPreferences.storageCapacityDiskDevice;
        if (preferred !== "follow-io") {
            let found = false;
            for (let index = 1; index < options.length; index += 1) {
                if (options[index].value === preferred) {
                    found = true;
                    break;
                }
            }
            if (!found)
                options.push({
                    "value": preferred,
                    "label": preferred + " · " + I18n.tr("Currently unavailable")
                });
        }
        return options;
    }

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Clock style")
    }

    PreferenceGroup {
        ConnectedRect {
            id: clockStyleRow

            Layout.fillWidth: true
            implicitHeight: Math.max(M3Tokens.dp(60), clockStyleContent.implicitHeight + M3Tokens.padding.medium * 2)

            SettingsSearchAnchor {
                id: searchAnchor2
                target: clockStyleRow
                anchorId: "sidebar.section.clock-style"
            }

            RowLayout {
                id: clockStyleContent

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: "schedule"
                    iconSize: M3Tokens.size.iconM
                    fill: 1
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Style")
                        color: M3Tokens.color.m3onSurface
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                        font.weight: M3Tokens.type.baseline.bodyMedium.weight
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.cookieClockActive ? I18n.tr("Customizable analog polygon dial") : I18n.tr("Clean numeric clock face")
                        color: M3Tokens.color.m3onSurfaceVariant
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                        elide: Text.ElideRight
                    }
                }

                M3.ButtonGroup {
                    variant: "connected"
                    size: "xs"
                    buttonVariant: "tonal"
                    selectionMode: "single"
                    selectionRequired: true
                    model: [
                        {
                            "label": I18n.tr("Digital"),
                            "value": "digital"
                        },
                        {
                            "label": I18n.tr("Cookie"),
                            "value": "cookie"
                        }
                    ]
                    selectedIndex: root.cookieClockActive ? 1 : 0
                    onItemClicked: idx => UiPreferences.setSidebarClockStyle(idx === 1 ? "cookie" : "digital")
                }
            }
        }
    }

    // Cookie clock controls appear only when Cookie style is active.
    PreferenceHeader {
        visible: root.cookieClockActive
        text: I18n.tr("Dial geometry")
    }

    PreferenceGroup {
        visible: root.cookieClockActive

        PreferenceStepper {
            label: I18n.tr("Sides")
            subtext: I18n.tr("0 or 1 produces a circle; up to 40 sides")
            value: UiPreferences.sidebarCookieSides
            from: 0
            to: 40
            stepSize: 1
            onMoved: value => UiPreferences.setSidebarCookieSides(value)
        }

        PreferenceToggle {
            icon: "rotate_right"
            text: I18n.tr("Constantly rotate")
            checked: UiPreferences.sidebarCookieConstantlyRotate
            onToggled: UiPreferences.setSidebarCookieConstantlyRotate(checked)
        }

        PreferenceSelect {
            icon: "radio_button_checked"
            label: I18n.tr("Dial style")
            model: [
                {
                    "label": I18n.tr("None"),
                    "value": "none"
                },
                {
                    "label": I18n.tr("Dots"),
                    "value": "dots"
                },
                {
                    "label": I18n.tr("Full"),
                    "value": "full"
                },
                {
                    "label": I18n.tr("Digital"),
                    "value": "numbers"
                }
            ]
            currentValue: UiPreferences.sidebarCookieDialStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSidebarCookieDialStyle(value)
        }

        PreferenceToggle {
            icon: "access_time"
            text: I18n.tr("Hour marks")
            subtext: I18n.tr("Available with Dots or Full dials")
            enabled: UiPreferences.sidebarCookieDialStyle === "dots" || UiPreferences.sidebarCookieDialStyle === "full"
            checked: UiPreferences.sidebarCookieHourMarks
            onToggled: UiPreferences.setSidebarCookieHourMarks(checked)
        }

        PreferenceToggle {
            icon: "pin"
            text: I18n.tr("Digits in the middle")
            subtext: I18n.tr("Unavailable with the Numbers dial")
            enabled: UiPreferences.sidebarCookieDialStyle !== "numbers"
            checked: UiPreferences.sidebarCookieTimeIndicators
            onToggled: UiPreferences.setSidebarCookieTimeIndicators(checked)
        }
    }

    PreferenceHeader {
        visible: root.cookieClockActive
        text: I18n.tr("Hands & date")
    }

    PreferenceGroup {
        visible: root.cookieClockActive

        PreferenceSelect {
            icon: "schedule"
            label: I18n.tr("Hour hand")
            model: [
                {
                    "label": I18n.tr("None"),
                    "value": "hide"
                },
                {
                    "label": I18n.tr("Classic"),
                    "value": "classic"
                },
                {
                    "label": I18n.tr("Hollow"),
                    "value": "hollow"
                },
                {
                    "label": I18n.tr("Fill"),
                    "value": "fill"
                }
            ]
            currentValue: UiPreferences.sidebarCookieHourHandStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSidebarCookieHourHandStyle(value)
        }

        PreferenceSelect {
            icon: "schedule"
            label: I18n.tr("Minute hand")
            model: [
                {
                    "label": I18n.tr("None"),
                    "value": "hide"
                },
                {
                    "label": I18n.tr("Classic"),
                    "value": "classic"
                },
                {
                    "label": I18n.tr("Thin"),
                    "value": "thin"
                },
                {
                    "label": I18n.tr("Medium"),
                    "value": "medium"
                },
                {
                    "label": I18n.tr("Bold"),
                    "value": "bold"
                }
            ]
            currentValue: UiPreferences.sidebarCookieMinuteHandStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSidebarCookieMinuteHandStyle(value)
        }

        PreferenceSelect {
            icon: "timer"
            label: I18n.tr("Second hand")
            model: [
                {
                    "label": I18n.tr("None"),
                    "value": "hide"
                },
                {
                    "label": I18n.tr("Classic"),
                    "value": "classic"
                },
                {
                    "label": I18n.tr("Line"),
                    "value": "line"
                },
                {
                    "label": I18n.tr("Dots"),
                    "value": "dot"
                }
            ]
            currentValue: UiPreferences.sidebarCookieSecondHandStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSidebarCookieSecondHandStyle(value)
        }

        PreferenceSelect {
            icon: "calendar_today"
            label: I18n.tr("Date style")
            model: [
                {
                    "label": I18n.tr("None"),
                    "value": "hide"
                },
                {
                    "label": I18n.tr("Bubble"),
                    "value": "bubble"
                },
                {
                    "label": I18n.tr("Border"),
                    "value": "border"
                },
                {
                    "label": I18n.tr("Rect"),
                    "value": "rect"
                }
            ]
            currentValue: UiPreferences.sidebarCookieDateStyle
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSidebarCookieDateStyle(value)
        }
    }

    // System monitor hardware sources
    PreferenceHeader {
        text: I18n.tr("System monitor")
    }

    PreferenceGroup {
        PreferenceSelect {
            icon: "developer_board"
            label: I18n.tr("GPU")
            subtext: I18n.tr("Select the graphics device shown by the GPU card")
            model: root.gpuOptions
            currentValue: UiPreferences.systemMonitorGpuId
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setSystemMonitorGpuId(value)
        }

        PreferenceSelect {
            icon: "data_usage"
            label: I18n.tr("Disk capacity")
            subtext: I18n.tr("Select the physical disk shown by the capacity card")
            model: root.capacityDiskOptions
            currentValue: UiPreferences.storageCapacityDiskDevice
            inputRegionService: PopupInputRegionService
            onSelected: value => UiPreferences.setStorageCapacityDiskDevice(value)
        }

        PreferenceInput {
            id: intervalRow

            label: I18n.tr("System monitor snapshot interval")
            subtext: I18n.tr("Polling interval in milliseconds (100–60000 ms)")
            smallField: true
            value: String(UiPreferences.systemMonitorIntervalMs)
            validate: text => {
                const parsed = Number(text);
                return Number.isInteger(parsed) && parsed >= 100 && parsed <= 60000;
            }
            onEditingFinished: value => {
                UiPreferences.setSystemMonitorIntervalMs(Number(value));
                intervalRow.field.text = String(UiPreferences.systemMonitorIntervalMs);
            }
        }
    }
}
