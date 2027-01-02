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
import "../../commons/lib/SidebarPolicy.js" as SidebarPolicy

// Sidebars tab: Positions & lifecycle | Size & material | Panel content |
// Hot corners (relocated from retired AccountPage).
ColumnLayout {
    id: root

    readonly property var sideOptions: [
        {
            "label": I18n.tr("Left"),
            "value": "left"
        },
        {
            "label": I18n.tr("Right"),
            "value": "right"
        }
    ]

    readonly property var hotCornerIds: ["top-left", "top-right", "bottom-left", "bottom-right"]
    readonly property var hotCornerLabels: ({
            "top-left": I18n.tr("Top left"),
            "top-right": I18n.tr("Top right"),
            "bottom-left": I18n.tr("Bottom left"),
            "bottom-right": I18n.tr("Bottom right")
        })
    readonly property var hotCornerActionOptions: {
        const list = [
            {
                "value": "disabled",
                "label": I18n.tr("Disabled")
            },
            {
                "value": "overview",
                "label": I18n.tr("Overview")
            }
        ];
        if (CompositorDriver.supportsSpreadOverview) {
            list.push({
                "value": "spread",
                "label": I18n.tr("Spread windows")
            });
        }
        const entries = SidebarPolicy.configTargetEntries();
        for (let i = 0; i < entries.length; ++i) {
            list.push({
                "value": entries[i].id,
                "label": I18n.tr(entries[i].label)
            });
        }
        return list;
    }

    readonly property bool hotCornersModified: {
        for (let i = 0; i < root.hotCornerIds.length; ++i) {
            const id = root.hotCornerIds[i];
            const fallback = id === "top-left" ? "overview" : "disabled";
            if ((PersonalizationConfig.hotCornerActions[id] ?? fallback) !== fallback)
                return true;
        }
        return false;
    }

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    // 1. Placement & lifecycle
    PreferenceHeader {
        first: true
        text: I18n.tr("Placement & lifecycle")
    }

    PreferenceGroup {
        PreferenceSelect {
            id: dashboardSideSelect

            icon: "dashboard"
            label: I18n.tr("Dashboard sidebar position")
            model: root.sideOptions
            currentValue: PersonalizationConfig.dashboardSidebarSide
            modified: PersonalizationConfig.dashboardSidebarSide !== "left"
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setDashboardSidebarSide(value)
            onResetRequested: PersonalizationConfig.setDashboardSidebarSide("left")

            SettingsSearchAnchor {
                id: searchAnchor0
                target: dashboardSideSelect
                anchorId: "sidebar.section.sidebars"
            }
        }

        PreferenceSelect {
            icon: "tune"
            label: I18n.tr("Quick settings sidebar position")
            model: root.sideOptions
            currentValue: PersonalizationConfig.quickSettingsSidebarSide
            modified: PersonalizationConfig.quickSettingsSidebarSide !== "right"
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setQuickSettingsSidebarSide(value)
            onResetRequested: PersonalizationConfig.setQuickSettingsSidebarSide("right")
        }

        PreferenceToggle {
            icon: "memory"
            text: I18n.tr("Keep sidebar loaded")
            subtext: I18n.tr("Opens faster next time, but uses more memory")
            checked: PersonalizationConfig.keepSidebarsLoaded
            modified: PersonalizationConfig.keepSidebarsLoaded
            onToggled: PersonalizationConfig.setKeepSidebarsLoaded(checked)
            onResetRequested: PersonalizationConfig.setKeepSidebarsLoaded(false)
        }
    }

    // 2. Size & material
    PreferenceHeader {
        text: I18n.tr("Size & material")
        showReset: !PersonalizationConfig.sidebarFramed
            || PersonalizationConfig.dashboardSidebarWidth !== 420
            || PersonalizationConfig.quickSettingsWidth !== 440
            || PersonalizationConfig.quickSettingsHeightMode !== "auto"
            || PersonalizationConfig.sidebarOpacity >= 0
            || (CompositorDriver.supportsBlurRegions && !PersonalizationConfig.sidebarBlurEnabled)
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setSidebarFramed(true);
            PersonalizationConfig.setDashboardSidebarWidth(420);
            PersonalizationConfig.setQuickSettingsWidth(440);
            PersonalizationConfig.setQuickSettingsHeightMode("auto");
            PersonalizationConfig.setSidebarOpacity(-1);
            if (CompositorDriver.supportsBlurRegions)
                PersonalizationConfig.setSidebarBlurEnabled(true);
        }
    }

    PreferenceGroup {
        PreferenceToggle {
            icon: "rounded_corner"
            text: I18n.tr("Outer card frame")
            subtext: I18n.tr("Wrap sidebar sections in a unified card surface; turn off for floating elements")
            checked: PersonalizationConfig.sidebarFramed
            modified: !PersonalizationConfig.sidebarFramed
            onToggled: checked => PersonalizationConfig.setSidebarFramed(checked)
            onResetRequested: PersonalizationConfig.setSidebarFramed(true)
        }

        PreferenceSlider {
            icon: "view_sidebar"
            label: I18n.tr("Dashboard width")
            valueLabel: Math.round(PersonalizationConfig.dashboardSidebarWidth) + " px"
            value: PersonalizationConfig.dashboardSidebarWidth
            from: 340
            to: 560
            stepSize: 10
            modified: PersonalizationConfig.dashboardSidebarWidth !== 420
            onMoved: value => PersonalizationConfig.setDashboardSidebarWidth(Math.round(value))
            onResetRequested: PersonalizationConfig.setDashboardSidebarWidth(420)
        }

        PreferenceSlider {
            icon: "view_sidebar"
            label: I18n.tr("Quick settings width")
            valueLabel: Math.round(PersonalizationConfig.quickSettingsWidth) + " px"
            value: PersonalizationConfig.quickSettingsWidth
            from: 340
            to: 560
            stepSize: 10
            modified: PersonalizationConfig.quickSettingsWidth !== 440
            onMoved: value => PersonalizationConfig.setQuickSettingsWidth(Math.round(value))
            onResetRequested: PersonalizationConfig.setQuickSettingsWidth(440)
        }

        PreferenceSelect {
            icon: "height"
            label: I18n.tr("Quick settings height")
            model: [
                { "label": I18n.tr("Auto height"), "value": "auto" },
                { "label": I18n.tr("Full height"), "value": "full" }
            ]
            currentValue: PersonalizationConfig.quickSettingsHeightMode
            modified: PersonalizationConfig.quickSettingsHeightMode !== "auto"
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.setQuickSettingsHeightMode(value)
            onResetRequested: PersonalizationConfig.setQuickSettingsHeightMode("auto")
        }

        PreferenceToggle {
            icon: "opacity"
            text: I18n.tr("Follow theme opacity")
            checked: PersonalizationConfig.sidebarOpacity < 0
            modified: PersonalizationConfig.sidebarOpacity >= 0
            onToggled: checked => PersonalizationConfig.setSidebarOpacity(checked ? -1 : PersonalizationConfig.shellBackgroundOpacity, true)
            onResetRequested: PersonalizationConfig.setSidebarOpacity(-1, true)
        }

        PreferenceSlider {
            visible: PersonalizationConfig.sidebarOpacity >= 0
            icon: "tonality"
            label: I18n.tr("Sidebar opacity")
            valueLabel: Math.round(Math.max(0, PersonalizationConfig.sidebarOpacity) * 100) + " %"
            value: Math.round(Math.max(0, PersonalizationConfig.sidebarOpacity) * 100)
            from: 0
            to: 100
            stepSize: 5
            modified: PersonalizationConfig.sidebarOpacity >= 0
            onMoved: value => PersonalizationConfig.setSidebarOpacity(Math.round(value) / 100, false)
            onCommitted: value => PersonalizationConfig.setSidebarOpacity(Math.round(value) / 100, true)
            onResetRequested: PersonalizationConfig.setSidebarOpacity(-1, true)
        }

        PreferenceToggle {
            visible: CompositorDriver.supportsBlurRegions
            icon: "blur_on"
            text: I18n.tr("Background blur")
            subtext: BlurService.enabled ? "" : I18n.tr("Enable background blur in Theme first")
            enabled: BlurService.enabled
            checked: PersonalizationConfig.sidebarBlurEnabled
            modified: !PersonalizationConfig.sidebarBlurEnabled
            onToggled: PersonalizationConfig.setSidebarBlurEnabled(checked)
            onResetRequested: PersonalizationConfig.setSidebarBlurEnabled(true)
        }
    }

    // 3. Panel content
    PreferenceHeader {
        text: I18n.tr("Panel content")
    }

    PreferenceGroup {
        PreferenceToggle {
            icon: "music_note"
            text: I18n.tr("Compact media card")
            subtext: I18n.tr("Hide the seek bar to save vertical space in Quick settings")
            checked: PersonalizationConfig.sidebarMediaCardCompact
            modified: PersonalizationConfig.sidebarMediaCardCompact
            onToggled: PersonalizationConfig.setSidebarMediaCardCompact(checked)
            onResetRequested: PersonalizationConfig.setSidebarMediaCardCompact(false)
        }
    }

    // 4. Hot corners (relocated from retired AccountPage)
    PreferenceHeader {
        id: hotCornersHeader

        text: I18n.tr("Hot corners")
        showReset: root.hotCornersModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            for (let i = 0; i < root.hotCornerIds.length; ++i) {
                const id = root.hotCornerIds[i];
                PersonalizationConfig.setHotCornerAction(id, id === "top-left" ? "overview" : "disabled");
            }
        }

        SettingsSearchAnchor {
            target: hotCornersHeader
            anchorId: "sidebar.section.hot-corners"
        }
    }

    PreferenceGroup {
        Repeater {
            model: root.hotCornerIds

            delegate: PreferenceSelect {
                required property string modelData
                readonly property string defaultAction: modelData === "top-left" ? "overview" : "disabled"

                icon: "touch_app"
                label: root.hotCornerLabels[modelData]
                model: root.hotCornerActionOptions
                currentValue: PersonalizationConfig.hotCornerActions[modelData] ?? "disabled"
                modified: (PersonalizationConfig.hotCornerActions[modelData] ?? "disabled") !== defaultAction
                inputRegionService: PopupInputRegionService
                onSelected: value => PersonalizationConfig.setHotCornerAction(modelData, value)
                onResetRequested: PersonalizationConfig.setHotCornerAction(modelData, defaultAction)
            }
        }
    }
}
