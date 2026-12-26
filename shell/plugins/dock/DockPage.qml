import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "."
import qs.ui.preferences

NexusPageBase {
    id: root

    title: SpotlightCatalog.title("dock")

    // Window contract surface — consumed by ControlCenterWindow.
    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        InlineStatusBanner {
            Layout.fillWidth: true
            visible: DockService.configError.length > 0
            tone: "error"
            message: DockService.configError
        }

        // Appearance
        PreferenceHeader {
            first: true
            text: I18n.tr("Appearance")
        }

        PreferenceSelect {
            id: edgeSelect

            first: true
            label: I18n.tr("Screen edge")
            model: [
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
            currentValue: DockService.position
            inputRegionService: PopupInputRegionService
            onSelected: value => DockService.setOption("position", String(value))

            SettingsSearchAnchor {
                id: appearanceAnchor
                target: edgeSelect
                anchorId: "dock.section.appearance"
            }
        }

        PreferenceSelect {
            label: I18n.tr("Dock style")
            model: [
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
            currentValue: DockService.style
            inputRegionService: PopupInputRegionService
            onSelected: value => DockService.setOption("style", String(value))
        }

        PreferenceSlider {
            label: I18n.tr("Icon size")
            valueLabel: Math.round(DockService.iconSize) + " px"
            value: DockService.iconSize
            from: 28
            to: 64
            stepSize: 2
            onMoved: value => DockService.setOption("iconSize", Math.round(value))
        }

        PreferenceSlider {
            label: I18n.tr("Dock height")
            valueLabel: Math.round(DockService.dockHeight) + " px"
            value: DockService.dockHeight
            from: 48
            to: 100
            stepSize: 2
            onMoved: value => DockService.setOption("dockHeight", Math.round(value))
        }

        PreferenceToggle {
            text: I18n.tr("Show background")
            checked: DockService.showBackground
            onToggled: DockService.setOption("showBackground", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Background blur")
            enabled: BlurService.enabled && DockService.showBackground && DockService.style !== "pill"
            checked: DockService.blurEnabled
            onToggled: DockService.setOption("blurEnabled", checked)
        }

        PreferenceSlider {
            last: true
            label: I18n.tr("Screen edge margin")
            enabled: DockService.style !== "panel"
            valueLabel: Math.round(DockService.edgeMargin) + " px"
            value: DockService.edgeMargin
            from: 0
            to: 32
            stepSize: 1
            onMoved: value => DockService.setOption("edgeMargin", Math.round(value))
        }

        // Auto-hide
        PreferenceHeader {
            text: I18n.tr("Auto-hide")
        }

        PreferenceSelect {
            id: revealSelect

            first: true
            label: I18n.tr("Reveal mode")
            model: [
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
            currentValue: DockService.revealMode
            inputRegionService: PopupInputRegionService
            onSelected: value => DockService.setOption("revealMode", String(value))

            SettingsSearchAnchor {
                id: autohideAnchor
                target: revealSelect
                anchorId: "dock.section.autohide"
            }
        }

        PreferenceSlider {
            label: I18n.tr("Reveal delay")
            enabled: DockService.revealMode !== "pinned"
            valueLabel: Math.round(DockService.revealDelayMs) + " ms"
            value: DockService.revealDelayMs
            from: 0
            to: 600
            stepSize: 50
            onMoved: value => DockService.setOption("revealDelayMs", Math.round(value))
        }

        PreferenceToggle {
            last: true
            text: I18n.tr("Show on overview")
            checked: DockService.showOnOverview
            onToggled: DockService.setOption("showOnOverview", checked)
        }

        // Behavior
        PreferenceHeader {
            text: I18n.tr("Behavior")
        }

        PreferenceToggle {
            id: reorderToggle

            first: true
            text: I18n.tr("Drag to reorder")
            checked: DockService.enableDragReorder
            onToggled: DockService.setOption("enableDragReorder", checked)

            SettingsSearchAnchor {
                id: behaviorAnchor
                target: reorderToggle
                anchorId: "dock.section.behavior"
            }
        }

        PreferenceToggle {
            text: I18n.tr("Smart window indicator")
            checked: DockService.smartIndicator
            onToggled: DockService.setOption("smartIndicator", checked)
        }

        PreferenceToggle {
            last: true
            text: I18n.tr("Show all window dots")
            checked: DockService.showAllWindowDots
            onToggled: DockService.setOption("showAllWindowDots", checked)
        }
    }
}
