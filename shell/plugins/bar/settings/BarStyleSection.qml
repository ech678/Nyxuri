pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.theme
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import "../../../services/bar/BarDefaults.js" as BarDefaults
import "../common/lib/BarColorHelper.js" as BarColorHelper

// Style tab for Bar settings (pure M3 Expressive):
// - Primary Bar canvas & Widget capsules groups stay concise and scannable
// - Canvas surface/border/shadow, text color/outline, and Typography fold into
//   standard collapsed PreferenceCollapsibleGroups (matching the rest of Settings)
ColumnLayout {
    id: root

    readonly property var axes: PersonalizationConfig.barAxes
    readonly property bool isFramed: root.axes.shellMode === "framed"
    readonly property bool hasBarCanvas: root.axes.backplate || root.axes.lanePill

    readonly property var surfaceColorOptions: [
        {
            "value": "default",
            "label": I18n.tr("Default")
        },
        {
            "value": "layer0",
            "label": I18n.tr("Background")
        },
        {
            "value": "layer1",
            "label": I18n.tr("Surface layer")
        },
        {
            "value": "surfaceContainer",
            "label": I18n.tr("Surface container")
        },
        {
            "value": "surfaceContainerHigh",
            "label": I18n.tr("Surface container high")
        },
        {
            "value": "primaryContainer",
            "label": I18n.tr("Primary container")
        },
        {
            "value": "secondaryContainer",
            "label": I18n.tr("Secondary container")
        },
        {
            "value": "tertiaryContainer",
            "label": I18n.tr("Tertiary container")
        },
        {
            "value": "transparent",
            "label": I18n.tr("Transparent")
        },
        {
            "value": "custom",
            "label": I18n.tr("Custom hex")
        }
    ]

    readonly property var groupColorPickerOptions: PersonalizationConfig.barGroupColorOptions.concat([
        {
            "value": "custom",
            "label": I18n.tr("Custom hex")
        }
    ])

    readonly property var colorSchemeOptions: [
        {
            "value": "uniform",
            "label": I18n.tr("Uniform")
        },
        {
            "value": "tint",
            "label": I18n.tr("M3 tint")
        }
    ]

    readonly property var widgetTextColorOptions: [
        {
            "value": "default",
            "label": I18n.tr("Auto contrast")
        },
        {
            "value": "onSurface",
            "label": I18n.tr("Foreground")
        },
        {
            "value": "onSurfaceVariant",
            "label": I18n.tr("Muted foreground")
        },
        {
            "value": "primary",
            "label": I18n.tr("Primary accent")
        },
        {
            "value": "secondary",
            "label": I18n.tr("Secondary")
        },
        {
            "value": "tertiary",
            "label": I18n.tr("Tertiary")
        },
        {
            "value": "onPrimaryContainer",
            "label": I18n.tr("Primary ink")
        },
        {
            "value": "onSecondaryContainer",
            "label": I18n.tr("Secondary ink")
        },
        {
            "value": "onTertiaryContainer",
            "label": I18n.tr("Tertiary ink")
        },
        {
            "value": "custom",
            "label": I18n.tr("Custom hex")
        }
    ]

    readonly property var outlineColorOptions: [
        {
            "value": "outlineVariant",
            "label": I18n.tr("Outline variant")
        },
        {
            "value": "outline",
            "label": I18n.tr("Outline")
        },
        {
            "value": "primary",
            "label": I18n.tr("Primary")
        },
        {
            "value": "secondary",
            "label": I18n.tr("Secondary")
        },
        {
            "value": "tertiary",
            "label": I18n.tr("Tertiary")
        },
        {
            "value": "custom",
            "label": I18n.tr("Custom hex")
        }
    ]

    readonly property var barFontOptions: [
        {
            "value": "",
            "label": I18n.tr("Shell UI font")
        }
    ].concat(FontService.fontOptions || [])

    readonly property var barFontWeightOptions: [
        {
            "value": -1,
            "label": I18n.tr("Shell default")
        },
        {
            "value": 300,
            "label": I18n.tr("Light (300)")
        },
        {
            "value": 400,
            "label": I18n.tr("Regular (400)")
        },
        {
            "value": 500,
            "label": I18n.tr("Medium (500)")
        },
        {
            "value": 600,
            "label": I18n.tr("Semibold (600)")
        },
        {
            "value": 700,
            "label": I18n.tr("Bold (700)")
        }
    ]

    function selectColorValue(raw): string {
        return BarColorHelper.selectValue(raw, "default");
    }

    function indexIn(list, value): int {
        for (let i = 0; i < list.length; ++i) {
            if (list[i].value === value)
                return i;
        }
        return -1;
    }

    readonly property bool modBackplate: root.axes.backplate !== BarDefaults.DEFAULTS.backplate
    readonly property bool modLanePill: root.axes.lanePill !== BarDefaults.DEFAULTS.lanePill
    readonly property bool modSquareCorners: root.axes.squareCorners !== BarDefaults.DEFAULTS.squareCorners
    readonly property bool modSurfaceColor: root.axes.surfaceColor !== BarDefaults.DEFAULTS.surfaceColor
    readonly property bool modSurfaceTransparency: root.axes.surfaceTransparency !== BarDefaults.DEFAULTS.surfaceTransparency
    readonly property bool modBarOpacity: Math.abs(root.axes.barOpacity - BarDefaults.DEFAULTS.barOpacity) > 0.01
    readonly property bool modBlurEnabled: root.axes.blurEnabled !== BarDefaults.DEFAULTS.blurEnabled
    readonly property bool modShadowEnabled: root.axes.shadowEnabled !== BarDefaults.DEFAULTS.shadowEnabled
    readonly property bool modShadowOpacity: Math.abs(root.axes.shadowOpacity - BarDefaults.DEFAULTS.shadowOpacity) > 0.01
    readonly property bool modBorderEnabled: root.axes.borderEnabled !== BarDefaults.DEFAULTS.borderEnabled
    readonly property bool modBorderThickness: root.axes.borderThickness !== BarDefaults.DEFAULTS.borderThickness

    readonly property bool canvasModified: root.modBackplate
        || (!root.isFramed && root.modLanePill)
        || root.modBarOpacity
        || ((root.hasBarCanvas || root.axes.widgetStyle !== "flat") && root.modBlurEnabled)

    readonly property int canvasDetailOverrideCount: (root.modSquareCorners ? 1 : 0)
        + (root.hasBarCanvas && root.modSurfaceColor ? 1 : 0)
        + (root.hasBarCanvas && root.modSurfaceTransparency ? 1 : 0)
        + (root.hasBarCanvas && root.modShadowEnabled ? 1 : 0)
        + (root.hasBarCanvas && root.modBorderEnabled ? 1 : 0)

    readonly property bool modWidgetStyle: root.axes.widgetStyle !== BarDefaults.DEFAULTS.widgetStyle
    readonly property bool modTint: root.axes.tint !== BarDefaults.DEFAULTS.tint
    readonly property bool modGroupColor: root.axes.groupColor !== BarDefaults.DEFAULTS.groupColor
    readonly property bool modWidgetTransparency: Math.abs(root.axes.widgetTransparency - BarDefaults.DEFAULTS.widgetTransparency) > 0.01
    readonly property bool modCapsuleRadius: root.axes.capsuleRadius !== BarDefaults.DEFAULTS.capsuleRadius
    readonly property bool modWidgetRadius: root.axes.widgetRadius !== BarDefaults.DEFAULTS.widgetRadius
    readonly property bool modWidgetTextColor: root.axes.widgetTextColor !== BarDefaults.DEFAULTS.widgetTextColor
    readonly property bool modWidgetOutlineEnabled: root.axes.widgetOutlineEnabled !== BarDefaults.DEFAULTS.widgetOutlineEnabled
    readonly property bool modWidgetOutlineThickness: root.axes.widgetOutlineThickness !== BarDefaults.DEFAULTS.widgetOutlineThickness
    readonly property bool modWidgetOutlineColor: root.axes.widgetOutlineColor !== BarDefaults.DEFAULTS.widgetOutlineColor
    readonly property bool modWidgetOutlineOpacity: Math.abs(root.axes.widgetOutlineOpacity - BarDefaults.DEFAULTS.widgetOutlineOpacity) > 0.01
    readonly property bool modHoverHighlight: root.axes.hoverHighlight !== BarDefaults.DEFAULTS.hoverHighlight

    readonly property bool capsulesModified: root.modWidgetStyle
        || root.modTint
        || (!root.axes.tint && root.axes.widgetStyle !== "flat" && root.modGroupColor)
        || (root.axes.widgetStyle !== "flat" && (root.modWidgetTransparency || root.modCapsuleRadius || (root.axes.capsuleRadius === "px" && root.modWidgetRadius)))
        || root.modHoverHighlight

    readonly property int capsuleDetailOverrideCount: (root.modWidgetTextColor ? 1 : 0)
        + (root.axes.widgetStyle !== "flat" && root.modWidgetOutlineEnabled ? 1 : 0)
        + (root.axes.widgetStyle !== "flat" && root.axes.widgetOutlineEnabled && root.modWidgetOutlineThickness ? 1 : 0)
        + (root.axes.widgetStyle !== "flat" && root.axes.widgetOutlineEnabled && root.modWidgetOutlineColor ? 1 : 0)
        + (root.axes.widgetStyle !== "flat" && root.axes.widgetOutlineEnabled && root.modWidgetOutlineOpacity ? 1 : 0)

    readonly property bool modFontFamily: String(root.axes.fontFamily || "") !== BarDefaults.DEFAULTS.fontFamily
    readonly property bool modFontWeight: Number(root.axes.fontWeight ?? -1) !== BarDefaults.DEFAULTS.fontWeight
    readonly property int typographyOverrideCount: (root.modFontFamily ? 1 : 0) + (root.modFontWeight ? 1 : 0)

    spacing: M3Tokens.dp(2)

    // ---- 1. Bar canvas ----
    PreferenceHeader {
        first: true
        text: I18n.tr("Bar canvas")
        showReset: root.canvasModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setBarBackplate(BarDefaults.DEFAULTS.backplate);
            PersonalizationConfig.setBarLanePill(BarDefaults.DEFAULTS.lanePill);
            PersonalizationConfig.setBarOpacity(BarDefaults.DEFAULTS.barOpacity);
            PersonalizationConfig.setBarBlurEnabled(BarDefaults.DEFAULTS.blurEnabled);
        }
    }

    PreferenceGroup {
        PreferenceToggle {
            icon: "layers"
            text: I18n.tr("Show bar background")
            subtext: I18n.tr("Paint continuous surface plate behind all lanes; turn off for transparent floating pills")
            checked: root.axes.backplate
            modified: root.modBackplate
            onToggled: checked => PersonalizationConfig.setBarBackplate(checked)
            onResetRequested: PersonalizationConfig.setBarBackplate(BarDefaults.DEFAULTS.backplate)
        }

        PreferenceToggle {
            visible: !root.isFramed
            icon: "view_agenda"
            text: I18n.tr("Section wrappers (end4)")
            subtext: I18n.tr("Wrap Left, Center, and Right lanes in shared outer background containers")
            checked: root.axes.lanePill
            modified: root.modLanePill
            onToggled: checked => PersonalizationConfig.setBarLanePill(checked)
            onResetRequested: PersonalizationConfig.setBarLanePill(BarDefaults.DEFAULTS.lanePill)
        }

        PreferenceSlider {
            icon: "opacity"
            label: I18n.tr("Overall bar opacity")
            from: 0.1
            to: 1.0
            stepSize: 0.05
            value: root.axes.barOpacity
            valueLabel: Math.round(root.axes.barOpacity * 100) + "%"
            modified: root.modBarOpacity
            onMoved: value => PersonalizationConfig.setBarOpacity(Math.round(value * 100) / 100)
            onResetRequested: PersonalizationConfig.setBarOpacity(BarDefaults.DEFAULTS.barOpacity)
        }

        PreferenceToggle {
            visible: root.hasBarCanvas || root.axes.widgetStyle !== "flat"
            icon: "blur_on"
            text: I18n.tr("Backdrop blur")
            checked: root.axes.blurEnabled
            modified: root.modBlurEnabled
            onToggled: checked => PersonalizationConfig.setBarBlurEnabled(checked)
            onResetRequested: PersonalizationConfig.setBarBlurEnabled(BarDefaults.DEFAULTS.blurEnabled)
        }
    }

    PreferenceCollapsibleGroup {
        title: I18n.tr("Surface color, corners, border & shadow")
        subtitle: root.canvasDetailOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.canvasDetailOverrideCount) : I18n.tr("Using bar defaults")
        icon: "format_paint"
        expanded: false

        PreferenceToggle {
            icon: "crop_square"
            text: I18n.tr("Square corners")
            checked: root.axes.squareCorners
            modified: root.modSquareCorners
            onToggled: checked => PersonalizationConfig.setBarSquareCorners(checked)
            onResetRequested: PersonalizationConfig.setBarSquareCorners(BarDefaults.DEFAULTS.squareCorners)
        }

        PreferenceSelect {
            visible: root.hasBarCanvas
            icon: "palette"
            label: I18n.tr("Surface color")
            model: root.surfaceColorOptions
            currentValue: root.selectColorValue(root.axes.surfaceColor)
            inputRegionService: PopupInputRegionService
            modified: root.modSurfaceColor
            onSelected: value => PersonalizationConfig.setBarSurfaceColor(BarColorHelper.resolvePick(value, root.axes.surfaceColor, "#1b1f22"))
            onResetRequested: PersonalizationConfig.setBarSurfaceColor(BarDefaults.DEFAULTS.surfaceColor)
        }

        PreferenceInput {
            visible: root.hasBarCanvas && BarColorHelper.isCustomColor(root.axes.surfaceColor)
            label: I18n.tr("Custom surface hex")
            placeholderText: "#1b1f22"
            value: root.axes.surfaceColor
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #1b1f22")
            modified: BarColorHelper.isCustomColor(root.axes.surfaceColor)
            onEditingFinished: value => PersonalizationConfig.setBarSurfaceColor(String(value || "").trim())
            onResetRequested: PersonalizationConfig.setBarSurfaceColor(BarDefaults.DEFAULTS.surfaceColor)
        }

        PreferenceSlider {
            visible: root.hasBarCanvas
            icon: "tonality"
            label: I18n.tr("Surface opacity")
            from: -0.05
            to: 1.0
            stepSize: 0.05
            value: root.axes.surfaceTransparency
            valueLabel: root.axes.surfaceTransparency < 0 ? I18n.tr("Auto") : Math.round(root.axes.surfaceTransparency * 100) + "%"
            modified: root.modSurfaceTransparency
            onMoved: value => PersonalizationConfig.setBarSurfaceTransparency(value < 0 ? -1 : Math.round(value * 100) / 100)
            onResetRequested: PersonalizationConfig.setBarSurfaceTransparency(BarDefaults.DEFAULTS.surfaceTransparency)
        }

        PreferenceToggle {
            visible: root.hasBarCanvas
            icon: "shadow"
            text: I18n.tr("Drop shadow")
            checked: root.axes.shadowEnabled
            modified: root.modShadowEnabled
            onToggled: checked => PersonalizationConfig.setBarShadowEnabled(checked)
            onResetRequested: PersonalizationConfig.setBarShadowEnabled(BarDefaults.DEFAULTS.shadowEnabled)
        }

        PreferenceSlider {
            visible: root.hasBarCanvas && root.axes.shadowEnabled
            icon: "blur_circular"
            label: I18n.tr("Shadow strength")
            from: 0.05
            to: 1.0
            stepSize: 0.05
            value: root.axes.shadowOpacity
            valueLabel: Math.round(root.axes.shadowOpacity * 100) + "%"
            modified: root.modShadowOpacity
            onMoved: value => PersonalizationConfig.setBarShadowOpacity(Math.round(value * 100) / 100)
            onResetRequested: PersonalizationConfig.setBarShadowOpacity(BarDefaults.DEFAULTS.shadowOpacity)
        }

        PreferenceToggle {
            visible: root.hasBarCanvas
            icon: "border_style"
            text: I18n.tr("Canvas border")
            checked: root.axes.borderEnabled
            modified: root.modBorderEnabled
            onToggled: checked => PersonalizationConfig.setBarBorderEnabled(checked)
            onResetRequested: PersonalizationConfig.setBarBorderEnabled(BarDefaults.DEFAULTS.borderEnabled)
        }

        PreferenceSlider {
            visible: root.hasBarCanvas && root.axes.borderEnabled
            icon: "line_weight"
            label: I18n.tr("Border thickness")
            from: 1
            to: 4
            stepSize: 1
            value: root.axes.borderThickness
            valueLabel: root.axes.borderThickness + " px"
            modified: root.modBorderThickness
            onMoved: value => PersonalizationConfig.setBarBorderThickness(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarBorderThickness(BarDefaults.DEFAULTS.borderThickness)
        }
    }

    // ---- 2. Widget capsules ----
    PreferenceHeader {
        text: I18n.tr("Widget capsules")
        showReset: root.capsulesModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.setBarWidgetStyle(BarDefaults.DEFAULTS.widgetStyle);
            PersonalizationConfig.setBarTint(BarDefaults.DEFAULTS.tint);
            PersonalizationConfig.setBarGroupColor(BarDefaults.DEFAULTS.groupColor);
            PersonalizationConfig.setBarWidgetTransparency(BarDefaults.DEFAULTS.widgetTransparency);
            PersonalizationConfig.setBarCapsuleRadius(BarDefaults.DEFAULTS.capsuleRadius);
            PersonalizationConfig.setBarWidgetRadius(BarDefaults.DEFAULTS.widgetRadius);
            PersonalizationConfig.setBarHoverHighlight(BarDefaults.DEFAULTS.hoverHighlight);
        }
    }

    PreferenceGroup {
        id: capsulesGroup

        SettingsSearchAnchor {
            target: capsulesGroup
            anchorId: "bar.appearance.capsules"
        }

        BarSegmentedRow {
            icon: "pill"
            label: I18n.tr("Capsule style")
            subtext: I18n.tr("Separate pills, merged neighbors, or bare widgets")
            model: PersonalizationConfig.barWidgetStyleOptions
            selectedIndex: root.indexIn(PersonalizationConfig.barWidgetStyleOptions, root.axes.widgetStyle)
            modified: root.modWidgetStyle
            onItemClicked: idx => PersonalizationConfig.setBarWidgetStyle(String(PersonalizationConfig.barWidgetStyleOptions[idx].value))
            onResetRequested: PersonalizationConfig.setBarWidgetStyle(BarDefaults.DEFAULTS.widgetStyle)
        }

        BarSegmentedRow {
            icon: "color_lens"
            label: I18n.tr("Color scheme")
            model: root.colorSchemeOptions
            selectedIndex: root.axes.tint ? 1 : 0
            modified: root.modTint
            onItemClicked: idx => PersonalizationConfig.setBarTint(String(root.colorSchemeOptions[idx].value) === "tint")
            onResetRequested: PersonalizationConfig.setBarTint(BarDefaults.DEFAULTS.tint)
        }

        PreferenceSelect {
            visible: !root.axes.tint && root.axes.widgetStyle !== "flat"
            icon: "format_color_fill"
            label: I18n.tr("Capsule color")
            model: root.groupColorPickerOptions
            currentValue: root.selectColorValue(root.axes.groupColor)
            inputRegionService: PopupInputRegionService
            modified: root.modGroupColor
            onSelected: value => PersonalizationConfig.setBarGroupColor(BarColorHelper.resolvePick(value, root.axes.groupColor, "#252b2d"))
            onResetRequested: PersonalizationConfig.setBarGroupColor(BarDefaults.DEFAULTS.groupColor)
        }

        PreferenceInput {
            visible: !root.axes.tint && root.axes.widgetStyle !== "flat" && BarColorHelper.isCustomColor(root.axes.groupColor)
            label: I18n.tr("Custom capsule hex")
            placeholderText: "#252b2d"
            value: root.axes.groupColor
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #252b2d")
            modified: BarColorHelper.isCustomColor(root.axes.groupColor)
            onEditingFinished: value => PersonalizationConfig.setBarGroupColor(String(value || "").trim())
            onResetRequested: PersonalizationConfig.setBarGroupColor(BarDefaults.DEFAULTS.groupColor)
        }

        PreferenceSlider {
            visible: root.axes.widgetStyle !== "flat"
            icon: "tonality"
            label: I18n.tr("Capsule opacity")
            from: 0.0
            to: 1.0
            stepSize: 0.01
            value: root.axes.widgetTransparency
            valueLabel: Math.round(root.axes.widgetTransparency * 100) + "%"
            modified: root.modWidgetTransparency
            onMoved: value => PersonalizationConfig.setBarWidgetTransparency(Math.round(value * 100) / 100)
            onResetRequested: PersonalizationConfig.setBarWidgetTransparency(BarDefaults.DEFAULTS.widgetTransparency)
        }

        BarSegmentedRow {
            visible: root.axes.widgetStyle !== "flat"
            icon: "rounded_corner"
            label: I18n.tr("Corner shape")
            model: PersonalizationConfig.barCapsuleRadiusOptions
            selectedIndex: root.indexIn(PersonalizationConfig.barCapsuleRadiusOptions, root.axes.capsuleRadius)
            modified: root.modCapsuleRadius
            onItemClicked: idx => PersonalizationConfig.setBarCapsuleRadius(String(PersonalizationConfig.barCapsuleRadiusOptions[idx].value))
            onResetRequested: PersonalizationConfig.setBarCapsuleRadius(BarDefaults.DEFAULTS.capsuleRadius)
        }

        PreferenceSlider {
            visible: root.axes.widgetStyle !== "flat" && root.axes.capsuleRadius === "px"
            icon: "rounded_corner"
            label: I18n.tr("Custom capsule radius")
            from: 0
            to: 24
            stepSize: 1
            value: root.axes.widgetRadius < 0 ? 10 : root.axes.widgetRadius
            valueLabel: (root.axes.widgetRadius < 0 ? 10 : root.axes.widgetRadius) + " px"
            modified: root.modWidgetRadius
            onMoved: value => PersonalizationConfig.setBarWidgetRadius(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarWidgetRadius(BarDefaults.DEFAULTS.widgetRadius)
        }

        PreferenceToggle {
            icon: "touch_app"
            text: I18n.tr("Hover highlight")
            subtext: I18n.tr("Show Material ripple tint over capsules on pointer hover")
            checked: root.axes.hoverHighlight
            modified: root.modHoverHighlight
            onToggled: checked => PersonalizationConfig.setBarHoverHighlight(checked)
            onResetRequested: PersonalizationConfig.setBarHoverHighlight(BarDefaults.DEFAULTS.hoverHighlight)
        }
    }

    PreferenceCollapsibleGroup {
        title: I18n.tr("Text color & capsule outline")
        subtitle: root.capsuleDetailOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.capsuleDetailOverrideCount) : I18n.tr("Using bar defaults")
        icon: "border_color"
        expanded: false

        PreferenceSelect {
            icon: "format_color_text"
            label: I18n.tr("Text & icon color")
            model: root.widgetTextColorOptions
            currentValue: root.selectColorValue(root.axes.widgetTextColor)
            inputRegionService: PopupInputRegionService
            modified: root.modWidgetTextColor
            onSelected: value => PersonalizationConfig.setBarWidgetTextColor(BarColorHelper.resolvePick(value, root.axes.widgetTextColor, "#ffffff"))
            onResetRequested: PersonalizationConfig.setBarWidgetTextColor(BarDefaults.DEFAULTS.widgetTextColor)
        }

        PreferenceInput {
            visible: BarColorHelper.isCustomColor(root.axes.widgetTextColor)
            label: I18n.tr("Custom text hex")
            placeholderText: "#ffffff"
            value: root.axes.widgetTextColor
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #ffffff")
            modified: BarColorHelper.isCustomColor(root.axes.widgetTextColor)
            onEditingFinished: value => PersonalizationConfig.setBarWidgetTextColor(String(value || "").trim())
            onResetRequested: PersonalizationConfig.setBarWidgetTextColor(BarDefaults.DEFAULTS.widgetTextColor)
        }

        PreferenceToggle {
            visible: root.axes.widgetStyle !== "flat"
            icon: "border_outer"
            text: I18n.tr("Capsule outline")
            checked: root.axes.widgetOutlineEnabled
            modified: root.modWidgetOutlineEnabled
            onToggled: checked => PersonalizationConfig.setBarWidgetOutlineEnabled(checked)
            onResetRequested: PersonalizationConfig.setBarWidgetOutlineEnabled(BarDefaults.DEFAULTS.widgetOutlineEnabled)
        }

        PreferenceSlider {
            visible: root.axes.widgetStyle !== "flat" && root.axes.widgetOutlineEnabled
            icon: "line_weight"
            label: I18n.tr("Outline thickness")
            from: 1
            to: 4
            stepSize: 1
            value: root.axes.widgetOutlineThickness
            valueLabel: root.axes.widgetOutlineThickness + " px"
            modified: root.modWidgetOutlineThickness
            onMoved: value => PersonalizationConfig.setBarWidgetOutlineThickness(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarWidgetOutlineThickness(BarDefaults.DEFAULTS.widgetOutlineThickness)
        }

        PreferenceSelect {
            visible: root.axes.widgetStyle !== "flat" && root.axes.widgetOutlineEnabled
            icon: "border_color"
            label: I18n.tr("Outline color")
            model: root.outlineColorOptions
            currentValue: root.selectColorValue(root.axes.widgetOutlineColor)
            inputRegionService: PopupInputRegionService
            modified: root.modWidgetOutlineColor
            onSelected: value => PersonalizationConfig.setBarWidgetOutlineColor(BarColorHelper.resolvePick(value, root.axes.widgetOutlineColor, "#40484c"))
            onResetRequested: PersonalizationConfig.setBarWidgetOutlineColor(BarDefaults.DEFAULTS.widgetOutlineColor)
        }

        PreferenceInput {
            visible: root.axes.widgetStyle !== "flat" && root.axes.widgetOutlineEnabled && BarColorHelper.isCustomColor(root.axes.widgetOutlineColor)
            label: I18n.tr("Custom outline hex")
            placeholderText: "#40484c"
            value: root.axes.widgetOutlineColor
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #40484c")
            modified: BarColorHelper.isCustomColor(root.axes.widgetOutlineColor)
            onEditingFinished: value => PersonalizationConfig.setBarWidgetOutlineColor(String(value || "").trim())
            onResetRequested: PersonalizationConfig.setBarWidgetOutlineColor(BarDefaults.DEFAULTS.widgetOutlineColor)
        }

        PreferenceSlider {
            visible: root.axes.widgetStyle !== "flat" && root.axes.widgetOutlineEnabled
            icon: "tonality"
            label: I18n.tr("Outline opacity")
            from: 0.1
            to: 1.0
            stepSize: 0.05
            value: root.axes.widgetOutlineOpacity
            valueLabel: Math.round(root.axes.widgetOutlineOpacity * 100) + "%"
            modified: root.modWidgetOutlineOpacity
            onMoved: value => PersonalizationConfig.setBarWidgetOutlineOpacity(Math.round(value * 100) / 100)
            onResetRequested: PersonalizationConfig.setBarWidgetOutlineOpacity(BarDefaults.DEFAULTS.widgetOutlineOpacity)
        }
    }

    // ---- 3. Typography (collapsed by default) ----
    PreferenceCollapsibleGroup {
        title: I18n.tr("Typography")
        subtitle: root.typographyOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.typographyOverrideCount) : I18n.tr("Following shell UI font")
        icon: "font_download"
        expanded: false

        PreferenceSelect {
            icon: "font_download"
            label: I18n.tr("Bar font family")
            model: root.barFontOptions
            currentValue: String(root.axes.fontFamily || "")
            searchable: true
            inputRegionService: PopupInputRegionService
            modified: root.modFontFamily
            onSelected: value => PersonalizationConfig.setBarFontFamily(String(value || ""))
            onResetRequested: PersonalizationConfig.setBarFontFamily(BarDefaults.DEFAULTS.fontFamily)
        }

        PreferenceSelect {
            icon: "format_bold"
            label: I18n.tr("Bar font weight")
            model: root.barFontWeightOptions
            currentValue: Number(root.axes.fontWeight ?? -1)
            inputRegionService: PopupInputRegionService
            modified: root.modFontWeight
            onSelected: value => PersonalizationConfig.setBarFontWeight(Number(value))
            onResetRequested: PersonalizationConfig.setBarFontWeight(BarDefaults.DEFAULTS.fontWeight)
        }
    }
}
