pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.surfaces
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import "../../../services/bar/BarDefaults.js" as BarDefaults
import "../../../services/bar/DensityPresets.js" as DensityPresets

// Layout tab for Bar settings (pure M3 Expressive, matching DockPage):
// - Compact single-row Screen edge selector (Top | Bottom | Left | Right)
// - Shell mode, span mode, density presets, thickness, and scale
// - Fine-grained spacing & margins tucked inside a collapsed group
ColumnLayout {
    id: root

    readonly property var axes: PersonalizationConfig.barAxes
    readonly property bool isHorizontal: root.axes.position === "top" || root.axes.position === "bottom"
    readonly property bool isFloating: root.axes.shellMode === "floating"
    readonly property bool isStandard: root.axes.shellMode === "standard"
    readonly property bool isFramed: root.axes.shellMode === "framed"
    readonly property string densityLevel: DensityPresets.currentLevel("bar", root.axes)

    readonly property var edgeOptions: [
        {
            "value": "top",
            "label": I18n.tr("Top")
        },
        {
            "value": "bottom",
            "label": I18n.tr("Bottom")
        },
        {
            "value": "left",
            "label": I18n.tr("Left")
        },
        {
            "value": "right",
            "label": I18n.tr("Right")
        }
    ]

    readonly property var shellModeOptions: [
        {
            "value": "standard",
            "label": I18n.tr("Standard")
        },
        {
            "value": "floating",
            "label": I18n.tr("Floating")
        },
        {
            "value": "framed",
            "label": I18n.tr("Framed")
        }
    ]

    readonly property var lengthModeOptions: [
        {
            "value": "full",
            "label": I18n.tr("Full")
        },
        {
            "value": "fit",
            "label": I18n.tr("Fit")
        }
    ]

    readonly property var densityOptions: [
        {
            "value": "mini",
            "label": I18n.tr("Mini")
        },
        {
            "value": "dense",
            "label": I18n.tr("Dense")
        },
        {
            "value": "compact",
            "label": I18n.tr("Compact")
        },
        {
            "value": "comfortable",
            "label": I18n.tr("Comfortable")
        },
        {
            "value": "spacious",
            "label": I18n.tr("Spacious")
        }
    ]

    function indexIn(list, value): int {
        for (let i = 0; i < list.length; ++i) {
            if (list[i].value === value)
                return i;
        }
        return -1;
    }

    function sentinelLabel(value): string {
        return BarDefaults.isAuto(value) ? I18n.tr("Auto") : Math.round(Number(value)) + " px";
    }

    readonly property bool modPosition: root.axes.position !== BarDefaults.DEFAULTS.position
    readonly property bool modShellMode: root.axes.shellMode !== BarDefaults.DEFAULTS.shellMode
    readonly property bool modEdgeMargin: root.axes.edgeMargin !== BarDefaults.DEFAULTS.edgeMargin
    readonly property bool modSideMargin: root.axes.sideMargin !== BarDefaults.DEFAULTS.sideMargin
    readonly property bool modRadius: root.axes.radius !== BarDefaults.DEFAULTS.radius
    readonly property bool modOuterCorners: root.axes.outerCorners !== BarDefaults.DEFAULTS.outerCorners
    readonly property bool modFrameThickness: root.axes.frameThickness !== BarDefaults.DEFAULTS.frameThickness
    readonly property bool modFrameRadius: root.axes.frameRadius !== BarDefaults.DEFAULTS.frameRadius
    readonly property bool modLengthMode: root.axes.lengthMode !== BarDefaults.DEFAULTS.lengthMode
    readonly property bool modSideMarginPercent: root.axes.sideMarginPercent !== BarDefaults.DEFAULTS.sideMarginPercent
    readonly property bool modInnerMargin: root.axes.innerMargin !== BarDefaults.DEFAULTS.innerMargin

    readonly property bool formModified: root.modPosition
        || root.modShellMode
        || (root.isFloating && (root.modEdgeMargin || root.modRadius))
        || (root.isStandard && root.modOuterCorners)
        || (root.isFramed && (root.modFrameThickness || root.modFrameRadius))
        || root.modLengthMode

    readonly property bool modThickness: root.isHorizontal
        ? root.axes.barThickness !== BarDefaults.DEFAULTS.barThickness
        : root.axes.verticalThickness !== BarDefaults.DEFAULTS.verticalThickness
    readonly property bool modFontScale: Math.abs(root.axes.fontScale - BarDefaults.DEFAULTS.fontScale) > 0.01
    readonly property bool modIconScale: Math.abs(root.axes.iconScale - BarDefaults.DEFAULTS.iconScale) > 0.01
    readonly property bool modSpacing: root.axes.spacing !== BarDefaults.DEFAULTS.spacing
    readonly property bool modInnerPadding: root.axes.innerPadding !== BarDefaults.DEFAULTS.innerPadding
    readonly property bool modCapsuleVerticalInset: root.axes.capsuleVerticalInset !== BarDefaults.DEFAULTS.capsuleVerticalInset
    readonly property bool modWidgetPadding: root.axes.widgetPadding !== BarDefaults.DEFAULTS.widgetPadding

    readonly property bool sizingModified: root.modThickness || root.modFontScale || root.modIconScale

    readonly property int spacingOverrideCount: (root.isFloating && root.modSideMargin ? 1 : 0)
        + (root.axes.lengthMode === "full" && root.modSideMarginPercent ? 1 : 0)
        + (root.modInnerMargin ? 1 : 0)
        + (root.modSpacing ? 1 : 0)
        + (root.modInnerPadding ? 1 : 0)
        + (root.modCapsuleVerticalInset ? 1 : 0)
        + (root.modWidgetPadding ? 1 : 0)

    spacing: M3Tokens.dp(2)

    // ---- 1. Form & position ----
    PreferenceHeader {
        first: true
        text: I18n.tr("Form & position")
        showReset: root.formModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setBarPosition(BarDefaults.DEFAULTS.position);
            PersonalizationConfig.setBarShellMode(BarDefaults.DEFAULTS.shellMode);
            PersonalizationConfig.setBarEdgeMargin(BarDefaults.DEFAULTS.edgeMargin);
            PersonalizationConfig.setBarRadius(BarDefaults.DEFAULTS.radius);
            PersonalizationConfig.setBarOuterCorners(BarDefaults.DEFAULTS.outerCorners);
            PersonalizationConfig.setBarFrameThickness(BarDefaults.DEFAULTS.frameThickness);
            PersonalizationConfig.setBarFrameRadius(BarDefaults.DEFAULTS.frameRadius);
            PersonalizationConfig.setBarLengthMode(BarDefaults.DEFAULTS.lengthMode);
        }
    }

    PreferenceGroup {
        BarSegmentedRow {
            id: edgePicker
            icon: "dock_to_bottom"
            label: I18n.tr("Screen edge")
            model: root.edgeOptions
            selectedIndex: root.indexIn(root.edgeOptions, root.axes.position)
            modified: root.modPosition
            onItemClicked: idx => PersonalizationConfig.setBarPosition(String(root.edgeOptions[idx].value))
            onResetRequested: PersonalizationConfig.setBarPosition(BarDefaults.DEFAULTS.position)

            SettingsSearchAnchor {
                target: edgePicker
                anchorId: "bar.appearance.position"
            }
        }

        BarSegmentedRow {
            icon: "web_asset"
            label: I18n.tr("Shell mode")
            subtext: I18n.tr("Standard sits on the edge; Floating detaches; Framed wraps all 4 edges")
            model: root.shellModeOptions
            selectedIndex: root.indexIn(root.shellModeOptions, root.axes.shellMode)
            modified: root.modShellMode
            onItemClicked: idx => PersonalizationConfig.setBarShellMode(String(root.shellModeOptions[idx].value))
            onResetRequested: PersonalizationConfig.setBarShellMode(BarDefaults.DEFAULTS.shellMode)
        }

        PreferenceSlider {
            visible: root.isFloating
            icon: "padding"
            label: I18n.tr("Screen edge gap")
            from: 1
            to: 48
            stepSize: 1
            value: Math.max(1, root.axes.edgeMargin)
            valueLabel: root.axes.edgeMargin + " px"
            modified: root.modEdgeMargin
            onMoved: value => PersonalizationConfig.setBarEdgeMargin(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarEdgeMargin(BarDefaults.DEFAULTS.edgeMargin)
        }

        PreferenceSlider {
            visible: root.isFloating
            icon: "rounded_corner"
            label: I18n.tr("Bar corner radius")
            from: -1
            to: 32
            stepSize: 1
            value: root.axes.radius
            valueLabel: root.sentinelLabel(root.axes.radius)
            modified: root.modRadius
            onMoved: value => PersonalizationConfig.setBarRadius(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarRadius(BarDefaults.DEFAULTS.radius)
        }

        PreferenceToggle {
            visible: root.isStandard
            icon: "rounded_corner"
            text: I18n.tr("Outer concave corners")
            subtext: I18n.tr("Curve outer screen edge corners smoothly into the desktop")
            checked: root.axes.outerCorners
            modified: root.modOuterCorners
            onToggled: checked => PersonalizationConfig.setBarOuterCorners(checked)
            onResetRequested: PersonalizationConfig.setBarOuterCorners(BarDefaults.DEFAULTS.outerCorners)
        }

        PreferenceSlider {
            visible: root.isFramed
            icon: "border_outer"
            label: I18n.tr("Frame border thickness")
            from: 4
            to: 32
            stepSize: 1
            value: root.axes.frameThickness
            valueLabel: root.axes.frameThickness + " px"
            modified: root.modFrameThickness
            onMoved: value => PersonalizationConfig.setBarFrameThickness(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarFrameThickness(BarDefaults.DEFAULTS.frameThickness)
        }

        PreferenceSlider {
            visible: root.isFramed
            icon: "rounded_corner"
            label: I18n.tr("Frame inner radius")
            from: 0
            to: 32
            stepSize: 1
            value: root.axes.frameRadius
            valueLabel: root.axes.frameRadius + " px"
            modified: root.modFrameRadius
            onMoved: value => PersonalizationConfig.setBarFrameRadius(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarFrameRadius(BarDefaults.DEFAULTS.frameRadius)
        }

        BarSegmentedRow {
            icon: "width"
            label: I18n.tr("Span mode")
            model: root.lengthModeOptions
            selectedIndex: root.indexIn(root.lengthModeOptions, root.axes.lengthMode)
            modified: root.modLengthMode
            onItemClicked: idx => PersonalizationConfig.setBarLengthMode(String(root.lengthModeOptions[idx].value))
            onResetRequested: PersonalizationConfig.setBarLengthMode(BarDefaults.DEFAULTS.lengthMode)
        }
    }

    // ---- 2. Sizing & rhythm ----
    PreferenceHeader {
        text: I18n.tr("Sizing & rhythm")
        showReset: root.sizingModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setBarThickness(BarDefaults.DEFAULTS.barThickness);
            PersonalizationConfig.setBarVerticalThickness(BarDefaults.DEFAULTS.verticalThickness);
            PersonalizationConfig.setBarFontScale(BarDefaults.DEFAULTS.fontScale);
            PersonalizationConfig.setBarIconScale(BarDefaults.DEFAULTS.iconScale);
        }
    }

    PreferenceGroup {
        BarSegmentedRow {
            icon: "density_medium"
            label: I18n.tr("Quick density")
            subtext: I18n.tr("Adjusts thickness, spacing, and scale")
            model: root.densityOptions
            selectedIndex: root.indexIn(root.densityOptions, root.densityLevel)
            selectionRequired: false
            onItemClicked: idx => PersonalizationConfig.applyBarDensityPreset(String(root.densityOptions[idx].value))
        }

        PreferenceSlider {
            icon: root.isHorizontal ? "height" : "width"
            label: root.isHorizontal ? I18n.tr("Bar height") : I18n.tr("Bar width")
            from: 20
            to: 64
            stepSize: 1
            value: root.isHorizontal ? root.axes.barThickness : root.axes.verticalThickness
            valueLabel: (root.isHorizontal ? root.axes.barThickness : root.axes.verticalThickness) + " px"
            modified: root.modThickness
            onMoved: value => {
                if (root.isHorizontal)
                    PersonalizationConfig.setBarThickness(Math.round(value));
                else
                    PersonalizationConfig.setBarVerticalThickness(Math.round(value));
            }
            onResetRequested: {
                if (root.isHorizontal)
                    PersonalizationConfig.setBarThickness(BarDefaults.DEFAULTS.barThickness);
                else
                    PersonalizationConfig.setBarVerticalThickness(BarDefaults.DEFAULTS.verticalThickness);
            }
        }

        PreferenceSlider {
            icon: "format_size"
            label: I18n.tr("Font scale")
            from: 0.7
            to: 1.5
            stepSize: 0.05
            value: root.axes.fontScale
            valueLabel: Math.round(root.axes.fontScale * 100) + "%"
            modified: root.modFontScale
            onMoved: value => PersonalizationConfig.setBarFontScale(value)
            onResetRequested: PersonalizationConfig.setBarFontScale(BarDefaults.DEFAULTS.fontScale)
        }

        PreferenceSlider {
            icon: "apps"
            label: I18n.tr("Icon scale")
            from: 0.7
            to: 1.5
            stepSize: 0.05
            value: root.axes.iconScale
            valueLabel: Math.round(root.axes.iconScale * 100) + "%"
            modified: root.modIconScale
            onMoved: value => PersonalizationConfig.setBarIconScale(value)
            onResetRequested: PersonalizationConfig.setBarIconScale(BarDefaults.DEFAULTS.iconScale)
        }
    }

    // ---- 3. Fine-grained spacing & margins (collapsed by default) ----
    PreferenceCollapsibleGroup {
        title: I18n.tr("Spacing & padding fine-tuning")
        subtitle: root.spacingOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.spacingOverrideCount) : I18n.tr("Using automatic defaults")
        icon: "space_dashboard"
        expanded: false

        PreferenceSlider {
            visible: root.isFloating
            icon: "space_bar"
            label: I18n.tr("End margin")
            from: -1
            to: 96
            stepSize: 1
            value: root.axes.sideMargin
            valueLabel: root.sentinelLabel(root.axes.sideMargin)
            modified: root.modSideMargin
            onMoved: value => PersonalizationConfig.setBarSideMargin(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarSideMargin(BarDefaults.DEFAULTS.sideMargin)
        }

        PreferenceSlider {
            visible: root.axes.lengthMode === "full"
            icon: "compare_arrows"
            label: I18n.tr("Shorten bar ends (%)")
            from: 0
            to: 45
            stepSize: 1
            value: root.axes.sideMarginPercent
            valueLabel: root.axes.sideMarginPercent === 0 ? I18n.tr("Full") : root.axes.sideMarginPercent + "%"
            modified: root.modSideMarginPercent
            onMoved: value => PersonalizationConfig.setBarSideMarginPercent(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarSideMarginPercent(BarDefaults.DEFAULTS.sideMarginPercent)
        }

        PreferenceSlider {
            icon: "expand"
            label: I18n.tr("Inner gap")
            from: 0
            to: 48
            stepSize: 1
            value: root.axes.innerMargin
            valueLabel: root.axes.innerMargin + " px"
            modified: root.modInnerMargin
            onMoved: value => PersonalizationConfig.setBarInnerMargin(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarInnerMargin(BarDefaults.DEFAULTS.innerMargin)
        }

        PreferenceSlider {
            icon: "view_week"
            label: I18n.tr("Widget spacing")
            from: -1
            to: 32
            stepSize: 1
            value: root.axes.spacing
            valueLabel: root.sentinelLabel(root.axes.spacing)
            modified: root.modSpacing
            onMoved: value => PersonalizationConfig.setBarSpacing(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarSpacing(BarDefaults.DEFAULTS.spacing)
        }

        PreferenceSlider {
            icon: "horizontal_distribute"
            label: I18n.tr("Lane end padding")
            from: -1
            to: 32
            stepSize: 1
            value: root.axes.innerPadding
            valueLabel: root.sentinelLabel(root.axes.innerPadding)
            modified: root.modInnerPadding
            onMoved: value => PersonalizationConfig.setBarInnerPadding(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarInnerPadding(BarDefaults.DEFAULTS.innerPadding)
        }

        PreferenceSlider {
            icon: "vertical_align_center"
            label: I18n.tr("Capsule vertical inset")
            from: 0
            to: 10
            stepSize: 1
            value: root.axes.capsuleVerticalInset
            valueLabel: root.axes.capsuleVerticalInset + " px"
            modified: root.modCapsuleVerticalInset
            onMoved: value => PersonalizationConfig.setBarCapsuleVerticalInset(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarCapsuleVerticalInset(BarDefaults.DEFAULTS.capsuleVerticalInset)
        }

        PreferenceSlider {
            icon: "padding"
            label: I18n.tr("Capsule inner padding")
            from: -1
            to: 24
            stepSize: 1
            value: root.axes.widgetPadding
            valueLabel: root.sentinelLabel(root.axes.widgetPadding)
            modified: root.modWidgetPadding
            onMoved: value => PersonalizationConfig.setBarWidgetPadding(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarWidgetPadding(BarDefaults.DEFAULTS.widgetPadding)
        }
    }
}
