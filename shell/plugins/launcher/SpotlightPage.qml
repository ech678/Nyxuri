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

// Spotlight / Launcher page: 3 clean PreferenceGroups separating Layout & sorting,
// Surface appearance, and Web search — with unified icon alignment and resets.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("spotlight")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false

    function closeChildWindows() {
        appOrderPicker.closeMenu();
        enginePicker.closeMenu();
    }

    readonly property var launcherStyleOptions: [
        {
            "label": I18n.tr("Spotlight"),
            "value": "spotlight"
        },
        {
            "label": I18n.tr("Edge drawer"),
            "value": "edge"
        }
    ]

    readonly property var layoutOptions: [
        {
            "label": I18n.tr("List"),
            "value": "list"
        },
        {
            "label": I18n.tr("Grid"),
            "value": "grid"
        }
    ]

    readonly property var applicationOrderOptions: [
        {
            "label": I18n.tr("Smart"),
            "value": "smart"
        },
        {
            "label": I18n.tr("Most used"),
            "value": "most-used"
        },
        {
            "label": I18n.tr("Recently used"),
            "value": "recently-used"
        },
        {
            "label": I18n.tr("Name"),
            "value": "name"
        }
    ]

    readonly property var engineOptions: UiPreferences.searchEngines.map(engine => ({
                "label": engine.label,
                "value": engine.id
            }))

    readonly property bool isGrid: UiPreferences.spotlightAppStyle === "grid"

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        // 1. Layout & sorting
        PreferenceHeader {
            first: true
            text: I18n.tr("Layout & sorting")
        }

        PreferenceGroup {
            ConnectedRect {
                id: launcherStyleRow

                Layout.fillWidth: true
                implicitHeight: Math.max(M3Tokens.dp(60), launcherStyleContent.implicitHeight + M3Tokens.padding.medium * 2)

                SettingsSearchAnchor {
                    id: searchAnchor0
                    target: launcherStyleRow
                    anchorId: "spotlight.section.applications"
                }

                RowLayout {
                    id: launcherStyleContent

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
                        text: I18n.tr("Launcher style")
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
                        model: root.launcherStyleOptions
                        selectedIndex: UiPreferences.launcherStyle === "edge" ? 1 : 0
                        onItemClicked: idx => UiPreferences.setLauncherStyle(root.launcherStyleOptions[idx].value)
                    }
                }
            }

            ConnectedRect {
                Layout.fillWidth: true
                implicitHeight: Math.max(M3Tokens.dp(60), layoutContent.implicitHeight + M3Tokens.padding.medium * 2)

                RowLayout {
                    id: layoutContent

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    spacing: M3Tokens.spacing.small

                    MaterialSymbol {
                        text: "grid_view"
                        iconSize: M3Tokens.size.iconM
                        fill: 1
                        color: M3Tokens.color.m3onSurfaceVariant
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Layout")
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
                        model: root.layoutOptions
                        selectedIndex: root.isGrid ? 1 : 0
                        onItemClicked: idx => UiPreferences.setSpotlightAppStyle(root.layoutOptions[idx].value)
                    }
                }
            }

            PreferenceSelect {
                id: appOrderPicker

                icon: "sort"
                label: I18n.tr("Application order")
                model: root.applicationOrderOptions
                currentValue: UiPreferences.spotlightAppOrder
                modified: UiPreferences.spotlightAppOrder !== "name"
                inputRegionService: PopupInputRegionService
                onSelected: value => UiPreferences.setSpotlightAppOrder(value)
                onResetRequested: UiPreferences.setSpotlightAppOrder("name")
            }

            PreferenceSlider {
                visible: root.isGrid
                icon: "apps"
                label: I18n.tr("Grid icon size")
                valueLabel: Math.round(PersonalizationConfig.spotlightIconSize) + " px"
                value: PersonalizationConfig.spotlightIconSize
                from: 36
                to: 96
                stepSize: 4
                modified: PersonalizationConfig.spotlightIconSize !== 56
                onMoved: value => PersonalizationConfig.setSpotlightIconSize(Math.round(value))
                onResetRequested: PersonalizationConfig.setSpotlightIconSize(56)
            }

            PreferenceSlider {
                visible: root.isGrid
                icon: "view_column"
                label: I18n.tr("Grid columns")
                valueLabel: PersonalizationConfig.spotlightGridColumns
                value: PersonalizationConfig.spotlightGridColumns
                from: 3
                to: 8
                stepSize: 1
                modified: PersonalizationConfig.spotlightGridColumns !== 5
                onMoved: value => PersonalizationConfig.setSpotlightGridColumns(Math.round(value))
                onResetRequested: PersonalizationConfig.setSpotlightGridColumns(5)
            }
        }

        // 2. Surface appearance
        PreferenceHeader {
            text: I18n.tr("Appearance")
            showReset: PersonalizationConfig.spotlightOpacity >= 0 || (CompositorDriver.supportsBlurRegions && !PersonalizationConfig.spotlightBlurEnabled)
            resetText: I18n.tr("Reset to default")
            onResetRequested: {
                PersonalizationConfig.setSpotlightOpacity(-1);
                if (CompositorDriver.supportsBlurRegions)
                    PersonalizationConfig.setSpotlightBlurEnabled(true);
            }
        }

        PreferenceGroup {
            PreferenceToggle {
                icon: "opacity"
                text: I18n.tr("Follow theme opacity")
                checked: PersonalizationConfig.spotlightOpacity < 0
                modified: PersonalizationConfig.spotlightOpacity >= 0
                onToggled: checked => PersonalizationConfig.setSpotlightOpacity(checked ? -1 : PersonalizationConfig.shellBackgroundOpacity, true)
                onResetRequested: PersonalizationConfig.setSpotlightOpacity(-1, true)
            }

            PreferenceSlider {
                visible: PersonalizationConfig.spotlightOpacity >= 0
                icon: "tonality"
                label: I18n.tr("Launcher opacity")
                valueLabel: Math.round(Math.max(0, PersonalizationConfig.spotlightOpacity) * 100) + " %"
                value: Math.round(Math.max(0, PersonalizationConfig.spotlightOpacity) * 100)
                from: 0
                to: 100
                stepSize: 5
                modified: PersonalizationConfig.spotlightOpacity >= 0
                onMoved: value => PersonalizationConfig.setSpotlightOpacity(Math.round(value) / 100, false)
                onCommitted: value => PersonalizationConfig.setSpotlightOpacity(Math.round(value) / 100, true)
                onResetRequested: PersonalizationConfig.setSpotlightOpacity(-1, true)
            }

            PreferenceToggle {
                visible: CompositorDriver.supportsBlurRegions
                icon: "blur_on"
                text: I18n.tr("Background blur")
                subtext: BlurService.enabled ? "" : I18n.tr("Enable background blur in Theme first")
                enabled: BlurService.enabled
                checked: PersonalizationConfig.spotlightBlurEnabled
                modified: !PersonalizationConfig.spotlightBlurEnabled
                onToggled: PersonalizationConfig.setSpotlightBlurEnabled(checked)
                onResetRequested: PersonalizationConfig.setSpotlightBlurEnabled(true)
            }
        }

        // 3. Web search
        PreferenceHeader {
            text: I18n.tr("Web search")
        }

        PreferenceGroup {
            PreferenceSelect {
                id: enginePicker

                icon: "language"
                label: I18n.tr("Search engine")
                model: root.engineOptions
                currentValue: UiPreferences.spotlightSearchEngine
                inputRegionService: PopupInputRegionService
                onSelected: value => UiPreferences.setSpotlightSearchEngine(value)

                SettingsSearchAnchor {
                    id: searchAnchor1
                    target: enginePicker
                    anchorId: "spotlight.section.web-search"
                }
            }
        }
    }
}
