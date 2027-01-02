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
import qs.ui.m3 as M3
import qs.ui.preferences
import "DockModel.js" as DockModel

NexusPageBase {
    id: root

    title: SpotlightCatalog.title("dock")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false

    readonly property var defaults: DockModel.defaults()
    readonly property bool isVertical: DockService.position === "left" || DockService.position === "right"

    readonly property var positionOptions: [
        {
            "label": I18n.tr("Bottom"),
            "value": "bottom"
        },
        {
            "label": I18n.tr("Top"),
            "value": "top"
        },
        {
            "label": I18n.tr("Left"),
            "value": "left"
        },
        {
            "label": I18n.tr("Right"),
            "value": "right"
        }
    ]

    readonly property var styleOptions: [
        {
            "label": I18n.tr("Floating"),
            "value": "float"
        },
        {
            "label": I18n.tr("Panel"),
            "value": "panel"
        },
        {
            "label": I18n.tr("Pill"),
            "value": "pill"
        }
    ]

    readonly property var revealOptions: [
        {
            "label": I18n.tr("Hover"),
            "value": "hover"
        },
        {
            "label": I18n.tr("Smart (hide with windows)"),
            "value": "desktop"
        },
        {
            "label": I18n.tr("Always visible"),
            "value": "pinned"
        }
    ]

    function indexIn(list, value) {
        for (let i = 0; i < list.length; ++i) {
            if (list[i].value === value)
                return i;
        }
        return 0;
    }

    readonly property bool appearanceModified: DockService.position !== defaults.position
        || DockService.style !== defaults.style
        || Math.round(DockService.iconSize) !== defaults.iconSize
        || Math.round(DockService.dockHeight) !== defaults.dockHeight
        || DockService.showBackground !== defaults.showBackground
        || (DockService.opacity >= 0)
        || (CompositorDriver.supportsBlurRegions && DockService.blurEnabled !== defaults.blurEnabled)
        || Math.round(DockService.edgeMargin) !== defaults.edgeMargin

    readonly property bool autohideModified: DockService.revealMode !== defaults.revealMode
        || Math.round(DockService.revealDelayMs) !== defaults.revealDelayMs
        || DockService.showOnOverview !== defaults.showOnOverview

    readonly property bool behaviorModified: DockService.enableDragReorder !== defaults.enableDragReorder
        || DockService.smartIndicator !== defaults.smartIndicator
        || DockService.showAllWindowDots !== defaults.showAllWindowDots

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
            visible: DockService.configError.length > 0
            tone: "error"
            message: DockService.configError
        }

        // Appearance
        PreferenceHeader {
            first: true
            text: I18n.tr("Appearance")
            showReset: root.appearanceModified
            resetText: I18n.tr("Reset to default")
            onResetRequested: {
                DockService.setOption("position", root.defaults.position);
                DockService.setOption("style", root.defaults.style);
                DockService.setOption("iconSize", root.defaults.iconSize);
                DockService.setOption("dockHeight", root.defaults.dockHeight);
                DockService.setOption("showBackground", root.defaults.showBackground);
                DockService.setOption("opacity", root.defaults.opacity);
                if (CompositorDriver.supportsBlurRegions)
                    DockService.setOption("blurEnabled", root.defaults.blurEnabled);
                DockService.setOption("edgeMargin", root.defaults.edgeMargin);
            }
        }

        PreferenceGroup {
            ConnectedRect {
                id: edgeSelectRow

                Layout.fillWidth: true
                implicitHeight: Math.max(M3Tokens.dp(60), edgeRowContent.implicitHeight + M3Tokens.padding.medium * 2)

                SettingsSearchAnchor {
                    id: appearanceAnchor
                    target: edgeSelectRow
                    anchorId: "dock.section.appearance"
                }

                RowLayout {
                    id: edgeRowContent

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    spacing: M3Tokens.spacing.small

                    MaterialSymbol {
                        text: "dock_to_bottom"
                        iconSize: M3Tokens.size.iconM
                        fill: 1
                        color: M3Tokens.color.m3onSurfaceVariant
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Screen edge")
                        color: M3Tokens.color.m3onSurface
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                        font.weight: M3Tokens.type.baseline.bodyMedium.weight
                        elide: Text.ElideRight
                    }

                    M3.ButtonGroup {
                        variant: "connected"
                        size: "xs"
                        buttonVariant: "tonal"
                        selectionMode: "single"
                        selectionRequired: true
                        model: root.positionOptions
                        selectedIndex: root.indexIn(root.positionOptions, DockService.position)
                        onItemClicked: idx => DockService.setOption("position", String(root.positionOptions[idx].value))
                    }
                }
            }

            ConnectedRect {
                Layout.fillWidth: true
                implicitHeight: Math.max(M3Tokens.dp(60), styleRowContent.implicitHeight + M3Tokens.padding.medium * 2)

                RowLayout {
                    id: styleRowContent

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    spacing: M3Tokens.spacing.small

                    MaterialSymbol {
                        text: "style"
                        iconSize: M3Tokens.size.iconM
                        fill: 1
                        color: M3Tokens.color.m3onSurfaceVariant
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Dock style")
                        color: M3Tokens.color.m3onSurface
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                        font.weight: M3Tokens.type.baseline.bodyMedium.weight
                        elide: Text.ElideRight
                    }

                    M3.ButtonGroup {
                        variant: "connected"
                        size: "xs"
                        buttonVariant: "tonal"
                        selectionMode: "single"
                        selectionRequired: true
                        model: root.styleOptions
                        selectedIndex: root.indexIn(root.styleOptions, DockService.style)
                        onItemClicked: idx => DockService.setOption("style", String(root.styleOptions[idx].value))
                    }
                }
            }

            PreferenceSlider {
                icon: "apps"
                label: I18n.tr("Icon size")
                valueLabel: Math.round(DockService.iconSize) + " px"
                value: DockService.iconSize
                from: 28
                to: 64
                stepSize: 2
                modified: Math.round(DockService.iconSize) !== root.defaults.iconSize
                onMoved: value => DockService.setOption("iconSize", Math.round(value))
                onResetRequested: DockService.setOption("iconSize", root.defaults.iconSize)
            }

            PreferenceSlider {
                icon: "height"
                label: root.isVertical ? I18n.tr("Dock thickness") : I18n.tr("Dock height")
                valueLabel: Math.round(DockService.dockHeight) + " px"
                value: DockService.dockHeight
                from: 48
                to: 100
                stepSize: 2
                modified: Math.round(DockService.dockHeight) !== root.defaults.dockHeight
                onMoved: value => DockService.setOption("dockHeight", Math.round(value))
                onResetRequested: DockService.setOption("dockHeight", root.defaults.dockHeight)
            }

            PreferenceToggle {
                icon: "layers"
                text: I18n.tr("Show background")
                checked: DockService.showBackground
                modified: DockService.showBackground !== root.defaults.showBackground
                onToggled: DockService.setOption("showBackground", checked)
                onResetRequested: DockService.setOption("showBackground", root.defaults.showBackground)
            }

            PreferenceToggle {
                icon: "opacity"
                text: I18n.tr("Follow theme opacity")
                enabled: DockService.showBackground && DockService.style !== "pill"
                checked: DockService.opacity < 0
                modified: DockService.opacity >= 0
                onToggled: checked => DockService.setOption("opacity", checked ? -1 : PersonalizationConfig.shellBackgroundOpacity, true)
                onResetRequested: DockService.setOption("opacity", -1, true)
            }

            PreferenceSlider {
                visible: DockService.opacity >= 0
                enabled: DockService.showBackground && DockService.style !== "pill"
                icon: "tonality"
                label: I18n.tr("Dock opacity")
                valueLabel: Math.round(Math.max(0, DockService.opacity) * 100) + " %"
                value: Math.round(Math.max(0, DockService.opacity) * 100)
                from: 0
                to: 100
                stepSize: 5
                modified: DockService.opacity >= 0
                onMoved: value => DockService.setOption("opacity", Math.round(value) / 100, false)
                onCommitted: value => DockService.setOption("opacity", Math.round(value) / 100, true)
                onResetRequested: DockService.setOption("opacity", -1, true)
            }

            PreferenceToggle {
                visible: CompositorDriver.supportsBlurRegions
                icon: "blur_on"
                text: I18n.tr("Background blur")
                subtext: !BlurService.enabled
                    ? I18n.tr("Enable background blur in Theme first")
                    : !DockService.showBackground
                        ? I18n.tr("Requires Show background")
                        : DockService.style === "pill"
                            ? I18n.tr("Not used in Pill style")
                            : ""
                enabled: BlurService.enabled && DockService.showBackground && DockService.style !== "pill"
                checked: DockService.blurEnabled
                modified: DockService.blurEnabled !== root.defaults.blurEnabled
                onToggled: DockService.setOption("blurEnabled", checked)
                onResetRequested: DockService.setOption("blurEnabled", root.defaults.blurEnabled)
            }

            PreferenceSlider {
                icon: "padding"
                label: I18n.tr("Screen edge margin")
                enabled: DockService.style !== "panel"
                valueLabel: DockService.style === "panel" ? I18n.tr("Off") : Math.round(DockService.edgeMargin) + " px"
                value: DockService.edgeMargin
                from: 0
                to: 32
                stepSize: 1
                modified: Math.round(DockService.edgeMargin) !== root.defaults.edgeMargin
                onMoved: value => DockService.setOption("edgeMargin", Math.round(value))
                onResetRequested: DockService.setOption("edgeMargin", root.defaults.edgeMargin)
            }
        }

        // Auto-hide
        PreferenceHeader {
            text: I18n.tr("Auto-hide")
            showReset: root.autohideModified
            resetText: I18n.tr("Reset to default")
            onResetRequested: {
                DockService.setOption("revealMode", root.defaults.revealMode);
                DockService.setOption("revealDelayMs", root.defaults.revealDelayMs);
                DockService.setOption("showOnOverview", root.defaults.showOnOverview);
            }
        }

        PreferenceGroup {
            PreferenceSelect {
                id: revealSelect

                icon: "visibility_off"
                label: I18n.tr("Reveal mode")
                model: root.revealOptions
                currentValue: DockService.revealMode
                modified: DockService.revealMode !== root.defaults.revealMode
                inputRegionService: PopupInputRegionService
                onSelected: value => DockService.setOption("revealMode", String(value))
                onResetRequested: DockService.setOption("revealMode", root.defaults.revealMode)

                SettingsSearchAnchor {
                    id: autohideAnchor
                    target: revealSelect
                    anchorId: "dock.section.autohide"
                }
            }

            PreferenceSlider {
                icon: "timer"
                label: I18n.tr("Reveal delay")
                enabled: DockService.revealMode !== "pinned"
                valueLabel: DockService.revealMode === "pinned" ? I18n.tr("Off") : Math.round(DockService.revealDelayMs) + " ms"
                value: DockService.revealDelayMs
                from: 0
                to: 600
                stepSize: 50
                modified: Math.round(DockService.revealDelayMs) !== root.defaults.revealDelayMs
                onMoved: value => DockService.setOption("revealDelayMs", Math.round(value))
                onResetRequested: DockService.setOption("revealDelayMs", root.defaults.revealDelayMs)
            }

            PreferenceToggle {
                icon: "dashboard"
                text: I18n.tr("Show on overview")
                checked: DockService.showOnOverview
                modified: DockService.showOnOverview !== root.defaults.showOnOverview
                onToggled: DockService.setOption("showOnOverview", checked)
                onResetRequested: DockService.setOption("showOnOverview", root.defaults.showOnOverview)
            }
        }

        // Behavior
        PreferenceHeader {
            text: I18n.tr("Behavior")
            showReset: root.behaviorModified
            resetText: I18n.tr("Reset to default")
            onResetRequested: {
                DockService.setOption("enableDragReorder", root.defaults.enableDragReorder);
                DockService.setOption("smartIndicator", root.defaults.smartIndicator);
                DockService.setOption("showAllWindowDots", root.defaults.showAllWindowDots);
            }
        }

        PreferenceGroup {
            PreferenceToggle {
                id: reorderToggle

                icon: "drag_indicator"
                text: I18n.tr("Drag to reorder")
                subtext: I18n.tr("Reorder pinned icons directly on the dock")
                checked: DockService.enableDragReorder
                modified: DockService.enableDragReorder !== root.defaults.enableDragReorder
                onToggled: DockService.setOption("enableDragReorder", checked)
                onResetRequested: DockService.setOption("enableDragReorder", root.defaults.enableDragReorder)

                SettingsSearchAnchor {
                    id: behaviorAnchor
                    target: reorderToggle
                    anchorId: "dock.section.behavior"
                }
            }

            PreferenceToggle {
                icon: "adjust"
                text: I18n.tr("Smart window indicator")
                subtext: I18n.tr("Highlight active app windows with adaptive pill sizing")
                checked: DockService.smartIndicator
                modified: DockService.smartIndicator !== root.defaults.smartIndicator
                onToggled: DockService.setOption("smartIndicator", checked)
                onResetRequested: DockService.setOption("smartIndicator", root.defaults.smartIndicator)
            }

            PreferenceToggle {
                icon: "more_horiz"
                text: I18n.tr("Show all window dots")
                subtext: I18n.tr("Display running dots for inactive apps, not only the focused app")
                checked: DockService.showAllWindowDots
                modified: DockService.showAllWindowDots !== root.defaults.showAllWindowDots
                onToggled: DockService.setOption("showAllWindowDots", checked)
                onResetRequested: DockService.setOption("showAllWindowDots", root.defaults.showAllWindowDots)
            }
        }
    }
}
