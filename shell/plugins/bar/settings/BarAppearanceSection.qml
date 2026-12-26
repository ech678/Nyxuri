import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../../services/BarDefaults.js" as BarDefaults
import "../../../services/DensityPresets.js" as DensityPresets
import "../common/BarColorHelper.js" as BarColorHelper
import qs.ui.preferences
import "../components"

// Appearance tab for Bar settings: orthogonally organized into four clean
// sections without preset walls, behavior toggles, or hot-corner leakage.
ColumnLayout {
    id: root

    readonly property var axes: PersonalizationConfig.barAxes
    readonly property bool isHorizontal: root.axes.position === "top" || root.axes.position === "bottom"
    readonly property bool isFloating: root.axes.shellMode === "floating"
    readonly property bool isStandard: root.axes.shellMode === "standard"
    readonly property bool isFramed: root.axes.shellMode === "framed"
    readonly property bool hasBarCanvas: root.axes.backplate || root.axes.lanePill

    readonly property var densityOptions: [
        {
            "value": "spacious",
            "label": I18n.tr("Spacious")
        },
        {
            "value": "comfortable",
            "label": I18n.tr("Comfortable")
        },
        {
            "value": "compact",
            "label": I18n.tr("Compact")
        },
        {
            "value": "dense",
            "label": I18n.tr("Dense")
        },
        {
            "value": "mini",
            "label": I18n.tr("Mini")
        }
    ]

    readonly property var shellModeOptions: [
        {
            "value": "standard",
            "label": I18n.tr("Standard (edge-flush)")
        },
        {
            "value": "floating",
            "label": I18n.tr("Floating (inset from edge)")
        },
        {
            "value": "framed",
            "label": I18n.tr("Framed (screen border)")
        }
    ]

    readonly property var edgeChoices: [
        {
            key: "top",
            label: I18n.tr("Top"),
            preview: "top"
        },
        {
            key: "bottom",
            label: I18n.tr("Bottom"),
            preview: "bottom"
        },
        {
            key: "left",
            label: I18n.tr("Left"),
            preview: "left"
        },
        {
            key: "right",
            label: I18n.tr("Right"),
            preview: "right"
        }
    ]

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

    readonly property var lengthModeOptions: [
        {
            "value": "full",
            "label": I18n.tr("Full span")
        },
        {
            "value": "fit",
            "label": I18n.tr("Fit content")
        }
    ]

    function selectColorValue(raw): string {
        return BarColorHelper.selectValue(raw, "default");
    }

    function sentinelLabel(value): string {
        return BarDefaults.isAuto(value) ? I18n.tr("Auto") : Math.round(Number(value)) + " px";
    }

    spacing: M3Tokens.dp(2)

    // ---- 1. Form & Position ----
    PreferenceHeader {
        first: true
        text: I18n.tr("Form & position")
    }

    PreferenceGroup {
        PreferenceVisualPicker {
            id: edgePicker
            previewMode: "edge"
            choices: root.edgeChoices
            selectedKey: root.axes.position
            onSelected: key => PersonalizationConfig.setBarPosition(key)

            SettingsSearchAnchor {
                target: edgePicker
                anchorId: "bar.appearance.position"
            }
        }

        PreferenceSelect {
            label: I18n.tr("Shell mode")
            subtext: I18n.tr("Standard sits on the screen edge, Floating detaches with margins, Framed wraps all 4 screen edges")
            model: root.shellModeOptions
            currentValue: root.axes.shellMode
            inputRegionService: PopupInputRegionService
            modified: root.axes.shellMode !== BarDefaults.DEFAULTS.shellMode
            onSelected: value => PersonalizationConfig.setBarShellMode(String(value))
            onResetRequested: PersonalizationConfig.setBarShellMode(BarDefaults.DEFAULTS.shellMode)
        }

        PreferenceSlider {
            visible: root.isFloating
            label: I18n.tr("Screen edge gap")
            from: 1
            to: 48
            stepSize: 1
            value: Math.max(1, root.axes.edgeMargin)
            valueLabel: root.axes.edgeMargin + " px"
            modified: root.axes.edgeMargin !== BarDefaults.DEFAULTS.edgeMargin
            onMoved: value => PersonalizationConfig.setBarEdgeMargin(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarEdgeMargin(BarDefaults.DEFAULTS.edgeMargin)
        }

        PreferenceSlider {
            visible: root.isFloating
            label: I18n.tr("End margin")
            from: -1
            to: 96
            stepSize: 1
            value: root.axes.sideMargin
            valueLabel: root.sentinelLabel(root.axes.sideMargin)
            modified: root.axes.sideMargin !== BarDefaults.DEFAULTS.sideMargin
            onMoved: value => PersonalizationConfig.setBarSideMargin(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarSideMargin(BarDefaults.DEFAULTS.sideMargin)
        }

        PreferenceSlider {
            visible: root.isFloating
            label: I18n.tr("Bar corner radius")
            from: -1
            to: 32
            stepSize: 1
            value: root.axes.radius
            valueLabel: root.sentinelLabel(root.axes.radius)
            modified: root.axes.radius !== BarDefaults.DEFAULTS.radius
            onMoved: value => PersonalizationConfig.setBarRadius(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarRadius(BarDefaults.DEFAULTS.radius)
        }

        PreferenceToggle {
            visible: root.isStandard
            text: I18n.tr("Outer concave corners")
            subtext: I18n.tr("Curve outer screen edge corners smoothly into the desktop")
            checked: root.axes.outerCorners
            modified: root.axes.outerCorners !== BarDefaults.DEFAULTS.outerCorners
            onToggled: checked => PersonalizationConfig.setBarOuterCorners(checked)
            onResetRequested: PersonalizationConfig.setBarOuterCorners(BarDefaults.DEFAULTS.outerCorners)
        }

        PreferenceSlider {
            visible: root.isFramed
            label: I18n.tr("Frame border thickness")
            from: 4
            to: 32
            stepSize: 1
            value: root.axes.frameThickness
            valueLabel: root.axes.frameThickness + " px"
            modified: root.axes.frameThickness !== BarDefaults.DEFAULTS.frameThickness
            onMoved: value => PersonalizationConfig.setBarFrameThickness(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarFrameThickness(BarDefaults.DEFAULTS.frameThickness)
        }

        PreferenceSlider {
            visible: root.isFramed
            label: I18n.tr("Frame inner radius")
            from: 0
            to: 32
            stepSize: 1
            value: root.axes.frameRadius
            valueLabel: root.axes.frameRadius + " px"
            modified: root.axes.frameRadius !== BarDefaults.DEFAULTS.frameRadius
            onMoved: value => PersonalizationConfig.setBarFrameRadius(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarFrameRadius(BarDefaults.DEFAULTS.frameRadius)
        }

        PreferenceSelect {
            label: I18n.tr("Span mode")
            model: root.lengthModeOptions
            currentValue: root.axes.lengthMode
            inputRegionService: PopupInputRegionService
            modified: root.axes.lengthMode !== BarDefaults.DEFAULTS.lengthMode
            onSelected: value => PersonalizationConfig.setBarLengthMode(String(value))
            onResetRequested: PersonalizationConfig.setBarLengthMode(BarDefaults.DEFAULTS.lengthMode)
        }

        PreferenceSlider {
            visible: root.axes.lengthMode === "full"
            label: I18n.tr("Shorten bar ends (%)")
            from: 0
            to: 45
            stepSize: 1
            value: root.axes.sideMarginPercent
            valueLabel: root.axes.sideMarginPercent === 0 ? I18n.tr("Full") : root.axes.sideMarginPercent + "%"
            modified: root.axes.sideMarginPercent !== BarDefaults.DEFAULTS.sideMarginPercent
            onMoved: value => PersonalizationConfig.setBarSideMarginPercent(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarSideMarginPercent(BarDefaults.DEFAULTS.sideMarginPercent)
        }

        PreferenceSlider {
            label: I18n.tr("Inner gap")
            from: 0
            to: 48
            stepSize: 1
            value: root.axes.innerMargin
            valueLabel: root.axes.innerMargin + " px"
            modified: root.axes.innerMargin !== BarDefaults.DEFAULTS.innerMargin
            onMoved: value => PersonalizationConfig.setBarInnerMargin(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarInnerMargin(BarDefaults.DEFAULTS.innerMargin)
        }
    }

    // ---- 2. Sizing & Rhythm ----
    PreferenceHeader {
        text: I18n.tr("Sizing & rhythm")
    }

    PreferenceGroup {
        PreferenceSlider {
            label: root.isHorizontal ? I18n.tr("Bar height") : I18n.tr("Bar width")
            from: 20
            to: 64
            stepSize: 1
            value: root.isHorizontal ? root.axes.barThickness : root.axes.verticalThickness
            valueLabel: (root.isHorizontal ? root.axes.barThickness : root.axes.verticalThickness) + " px"
            modified: root.isHorizontal ? (root.axes.barThickness !== BarDefaults.DEFAULTS.barThickness) : (root.axes.verticalThickness !== BarDefaults.DEFAULTS.verticalThickness)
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

        PreferenceSelect {
            label: I18n.tr("Quick density")
            subtext: I18n.tr("Batch-adjusts bar thickness, spacing, and font/icon scale")
            model: root.densityOptions
            currentValue: DensityPresets.currentLevel("bar", root.axes)
            fallbackText: I18n.tr("Custom")
            inputRegionService: PopupInputRegionService
            onSelected: value => PersonalizationConfig.applyBarDensityPreset(String(value))
        }

        PreferenceSlider {
            label: I18n.tr("Widget spacing")
            from: -1
            to: 32
            stepSize: 1
            value: root.axes.spacing
            valueLabel: root.sentinelLabel(root.axes.spacing)
            modified: root.axes.spacing !== BarDefaults.DEFAULTS.spacing
            onMoved: value => PersonalizationConfig.setBarSpacing(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarSpacing(BarDefaults.DEFAULTS.spacing)
        }

        PreferenceSlider {
            label: I18n.tr("Lane end padding")
            from: -1
            to: 32
            stepSize: 1
            value: root.axes.innerPadding
            valueLabel: root.sentinelLabel(root.axes.innerPadding)
            modified: root.axes.innerPadding !== BarDefaults.DEFAULTS.innerPadding
            onMoved: value => PersonalizationConfig.setBarInnerPadding(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarInnerPadding(BarDefaults.DEFAULTS.innerPadding)
        }

        PreferenceSlider {
            label: I18n.tr("Capsule vertical inset")
            from: 0
            to: 10
            stepSize: 1
            value: root.axes.capsuleVerticalInset
            valueLabel: root.axes.capsuleVerticalInset + " px"
            modified: root.axes.capsuleVerticalInset !== BarDefaults.DEFAULTS.capsuleVerticalInset
            onMoved: value => PersonalizationConfig.setBarCapsuleVerticalInset(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarCapsuleVerticalInset(BarDefaults.DEFAULTS.capsuleVerticalInset)
        }

        PreferenceSlider {
            label: I18n.tr("Capsule inner padding")
            from: -1
            to: 24
            stepSize: 1
            value: root.axes.widgetPadding
            valueLabel: root.sentinelLabel(root.axes.widgetPadding)
            modified: root.axes.widgetPadding !== BarDefaults.DEFAULTS.widgetPadding
            onMoved: value => PersonalizationConfig.setBarWidgetPadding(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarWidgetPadding(BarDefaults.DEFAULTS.widgetPadding)
        }
    }

    // ---- 3. Typography & Scale ----
    PreferenceHeader {
        text: I18n.tr("Typography & scale")
    }

    PreferenceGroup {
        PreferenceSlider {
            label: I18n.tr("Font scale")
            from: 0.7
            to: 1.5
            stepSize: 0.05
            value: root.axes.fontScale
            valueLabel: Math.round(root.axes.fontScale * 100) + "%"
            modified: Math.abs(root.axes.fontScale - BarDefaults.DEFAULTS.fontScale) > 0.01
            onMoved: value => PersonalizationConfig.setBarFontScale(value)
            onResetRequested: PersonalizationConfig.setBarFontScale(BarDefaults.DEFAULTS.fontScale)
        }

        PreferenceSlider {
            label: I18n.tr("Icon scale")
            from: 0.7
            to: 1.5
            stepSize: 0.05
            value: root.axes.iconScale
            valueLabel: Math.round(root.axes.iconScale * 100) + "%"
            modified: Math.abs(root.axes.iconScale - BarDefaults.DEFAULTS.iconScale) > 0.01
            onMoved: value => PersonalizationConfig.setBarIconScale(value)
            onResetRequested: PersonalizationConfig.setBarIconScale(BarDefaults.DEFAULTS.iconScale)
        }

        PreferenceSelect {
            label: I18n.tr("Bar font family")
            model: root.barFontOptions
            currentValue: String(root.axes.fontFamily || "")
            searchable: true
            inputRegionService: PopupInputRegionService
            modified: String(root.axes.fontFamily || "") !== BarDefaults.DEFAULTS.fontFamily
            onSelected: value => PersonalizationConfig.setBarFontFamily(String(value || ""))
            onResetRequested: PersonalizationConfig.setBarFontFamily(BarDefaults.DEFAULTS.fontFamily)
        }

        PreferenceSelect {
            label: I18n.tr("Bar font weight")
            model: root.barFontWeightOptions
            currentValue: Number(root.axes.fontWeight ?? -1)
            inputRegionService: PopupInputRegionService
            modified: Number(root.axes.fontWeight ?? -1) !== BarDefaults.DEFAULTS.fontWeight
            onSelected: value => PersonalizationConfig.setBarFontWeight(Number(value))
            onResetRequested: PersonalizationConfig.setBarFontWeight(BarDefaults.DEFAULTS.fontWeight)
        }
    }

    // ---- 4. Bar Canvas ----
    PreferenceHeader {
        text: I18n.tr("Bar canvas")
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Show bar background")
            subtext: I18n.tr("Paint continuous surface plate behind all lanes; turn off for transparent floating pills")
            checked: root.axes.backplate
            modified: root.axes.backplate !== BarDefaults.DEFAULTS.backplate
            onToggled: checked => PersonalizationConfig.setBarBackplate(checked)
            onResetRequested: PersonalizationConfig.setBarBackplate(BarDefaults.DEFAULTS.backplate)
        }

        PreferenceToggle {
            visible: !root.isFramed
            text: I18n.tr("Section wrappers (end4)")
            subtext: I18n.tr("Wrap Left, Center, and Right lanes in shared outer background containers")
            checked: root.axes.lanePill
            modified: root.axes.lanePill !== BarDefaults.DEFAULTS.lanePill
            onToggled: checked => PersonalizationConfig.setBarLanePill(checked)
            onResetRequested: PersonalizationConfig.setBarLanePill(BarDefaults.DEFAULTS.lanePill)
        }

        PreferenceToggle {
            text: I18n.tr("Square corners")
            checked: root.axes.squareCorners
            modified: root.axes.squareCorners !== BarDefaults.DEFAULTS.squareCorners
            onToggled: checked => PersonalizationConfig.setBarSquareCorners(checked)
            onResetRequested: PersonalizationConfig.setBarSquareCorners(BarDefaults.DEFAULTS.squareCorners)
        }

        PreferenceSelect {
            visible: root.hasBarCanvas
            label: I18n.tr("Surface color")
            model: root.surfaceColorOptions
            currentValue: root.selectColorValue(root.axes.surfaceColor)
            inputRegionService: PopupInputRegionService
            modified: root.axes.surfaceColor !== BarDefaults.DEFAULTS.surfaceColor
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
            label: I18n.tr("Surface opacity")
            from: -0.05
            to: 1.0
            stepSize: 0.05
            value: root.axes.surfaceTransparency
            valueLabel: root.axes.surfaceTransparency < 0 ? I18n.tr("Auto") : Math.round(root.axes.surfaceTransparency * 100) + "%"
            modified: root.axes.surfaceTransparency !== BarDefaults.DEFAULTS.surfaceTransparency
            onMoved: value => PersonalizationConfig.setBarSurfaceTransparency(value < 0 ? -1 : Math.round(value * 100) / 100)
            onResetRequested: PersonalizationConfig.setBarSurfaceTransparency(BarDefaults.DEFAULTS.surfaceTransparency)
        }

        PreferenceSlider {
            label: I18n.tr("Overall bar opacity")
            from: 0.1
            to: 1.0
            stepSize: 0.05
            value: root.axes.barOpacity
            valueLabel: Math.round(root.axes.barOpacity * 100) + "%"
            modified: Math.abs(root.axes.barOpacity - BarDefaults.DEFAULTS.barOpacity) > 0.01
            onMoved: value => PersonalizationConfig.setBarOpacity(Math.round(value * 100) / 100)
            onResetRequested: PersonalizationConfig.setBarOpacity(BarDefaults.DEFAULTS.barOpacity)
        }

        PreferenceToggle {
            visible: root.hasBarCanvas || root.axes.widgetStyle !== "flat"
            text: I18n.tr("Backdrop blur")
            checked: root.axes.blurEnabled
            modified: root.axes.blurEnabled !== BarDefaults.DEFAULTS.blurEnabled
            onToggled: checked => PersonalizationConfig.setBarBlurEnabled(checked)
            onResetRequested: PersonalizationConfig.setBarBlurEnabled(BarDefaults.DEFAULTS.blurEnabled)
        }

        PreferenceToggle {
            visible: root.hasBarCanvas
            text: I18n.tr("Drop shadow")
            checked: root.axes.shadowEnabled
            modified: root.axes.shadowEnabled !== BarDefaults.DEFAULTS.shadowEnabled
            onToggled: checked => PersonalizationConfig.setBarShadowEnabled(checked)
            onResetRequested: PersonalizationConfig.setBarShadowEnabled(BarDefaults.DEFAULTS.shadowEnabled)
        }

        PreferenceSlider {
            visible: root.hasBarCanvas && root.axes.shadowEnabled
            label: I18n.tr("Shadow strength")
            from: 0.05
            to: 1.0
            stepSize: 0.05
            value: root.axes.shadowOpacity
            valueLabel: Math.round(root.axes.shadowOpacity * 100) + "%"
            modified: Math.abs(root.axes.shadowOpacity - BarDefaults.DEFAULTS.shadowOpacity) > 0.01
            onMoved: value => PersonalizationConfig.setBarShadowOpacity(Math.round(value * 100) / 100)
            onResetRequested: PersonalizationConfig.setBarShadowOpacity(BarDefaults.DEFAULTS.shadowOpacity)
        }

        PreferenceToggle {
            visible: root.hasBarCanvas
            text: I18n.tr("Canvas border")
            checked: root.axes.borderEnabled
            modified: root.axes.borderEnabled !== BarDefaults.DEFAULTS.borderEnabled
            onToggled: checked => PersonalizationConfig.setBarBorderEnabled(checked)
            onResetRequested: PersonalizationConfig.setBarBorderEnabled(BarDefaults.DEFAULTS.borderEnabled)
        }

        PreferenceSlider {
            visible: root.hasBarCanvas && root.axes.borderEnabled
            label: I18n.tr("Border thickness")
            from: 1
            to: 4
            stepSize: 1
            value: root.axes.borderThickness
            valueLabel: root.axes.borderThickness + " px"
            modified: root.axes.borderThickness !== BarDefaults.DEFAULTS.borderThickness
            onMoved: value => PersonalizationConfig.setBarBorderThickness(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarBorderThickness(BarDefaults.DEFAULTS.borderThickness)
        }
    }

    // ---- 5. Widget Capsules (First-class always-visible group) ----
    PreferenceHeader {
        text: I18n.tr("Widget capsules")
    }

    PreferenceGroup {
        id: capsulesGroup

        SettingsSearchAnchor {
            target: capsulesGroup
            anchorId: "bar.appearance.capsules"
        }

        PreferenceSelect {
            label: I18n.tr("Capsule style")
            subtext: I18n.tr("Capsule gives each widget & group its own pill; Fused merges neighbors; Flat omits boxes")
            model: PersonalizationConfig.barWidgetStyleOptions
            currentValue: root.axes.widgetStyle
            inputRegionService: PopupInputRegionService
            modified: root.axes.widgetStyle !== BarDefaults.DEFAULTS.widgetStyle
            onSelected: value => PersonalizationConfig.setBarWidgetStyle(String(value))
            onResetRequested: PersonalizationConfig.setBarWidgetStyle(BarDefaults.DEFAULTS.widgetStyle)
        }

        PreferenceSelect {
            label: I18n.tr("Color scheme")
            model: [
                {
                    "value": "uniform",
                    "label": I18n.tr("Uniform theme / custom")
                },
                {
                    "value": "tint",
                    "label": I18n.tr("M3 multi-palette tint")
                }
            ]
            currentValue: root.axes.tint ? "tint" : "uniform"
            inputRegionService: PopupInputRegionService
            modified: root.axes.tint !== BarDefaults.DEFAULTS.tint
            onSelected: value => PersonalizationConfig.setBarTint(String(value) === "tint")
            onResetRequested: PersonalizationConfig.setBarTint(BarDefaults.DEFAULTS.tint)
        }

        PreferenceSelect {
            visible: !root.axes.tint && root.axes.widgetStyle !== "flat"
            label: I18n.tr("Capsule color")
            model: root.groupColorPickerOptions
            currentValue: root.selectColorValue(root.axes.groupColor)
            inputRegionService: PopupInputRegionService
            modified: root.axes.groupColor !== BarDefaults.DEFAULTS.groupColor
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
            label: I18n.tr("Capsule opacity")
            from: 0.0
            to: 1.0
            stepSize: 0.01
            value: root.axes.widgetTransparency
            valueLabel: Math.round(root.axes.widgetTransparency * 100) + "%"
            modified: Math.abs(root.axes.widgetTransparency - BarDefaults.DEFAULTS.widgetTransparency) > 0.01
            onMoved: value => PersonalizationConfig.setBarWidgetTransparency(Math.round(value * 100) / 100)
            onResetRequested: PersonalizationConfig.setBarWidgetTransparency(BarDefaults.DEFAULTS.widgetTransparency)
        }

        PreferenceSelect {
            visible: root.axes.widgetStyle !== "flat"
            label: I18n.tr("Corner shape")
            model: PersonalizationConfig.barCapsuleRadiusOptions
            currentValue: root.axes.capsuleRadius
            inputRegionService: PopupInputRegionService
            modified: root.axes.capsuleRadius !== BarDefaults.DEFAULTS.capsuleRadius
            onSelected: value => PersonalizationConfig.setBarCapsuleRadius(String(value))
            onResetRequested: PersonalizationConfig.setBarCapsuleRadius(BarDefaults.DEFAULTS.capsuleRadius)
        }

        PreferenceSlider {
            visible: root.axes.widgetStyle !== "flat" && root.axes.capsuleRadius === "px"
            label: I18n.tr("Custom capsule radius")
            from: 0
            to: 24
            stepSize: 1
            value: root.axes.widgetRadius < 0 ? 10 : root.axes.widgetRadius
            valueLabel: (root.axes.widgetRadius < 0 ? 10 : root.axes.widgetRadius) + " px"
            modified: root.axes.widgetRadius !== BarDefaults.DEFAULTS.widgetRadius
            onMoved: value => PersonalizationConfig.setBarWidgetRadius(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarWidgetRadius(BarDefaults.DEFAULTS.widgetRadius)
        }

        PreferenceSelect {
            label: I18n.tr("Text & icon color")
            model: root.widgetTextColorOptions
            currentValue: root.selectColorValue(root.axes.widgetTextColor)
            inputRegionService: PopupInputRegionService
            modified: root.axes.widgetTextColor !== BarDefaults.DEFAULTS.widgetTextColor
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
            text: I18n.tr("Capsule outline")
            checked: root.axes.widgetOutlineEnabled
            modified: root.axes.widgetOutlineEnabled !== BarDefaults.DEFAULTS.widgetOutlineEnabled
            onToggled: checked => PersonalizationConfig.setBarWidgetOutlineEnabled(checked)
            onResetRequested: PersonalizationConfig.setBarWidgetOutlineEnabled(BarDefaults.DEFAULTS.widgetOutlineEnabled)
        }

        PreferenceSlider {
            visible: root.axes.widgetStyle !== "flat" && root.axes.widgetOutlineEnabled
            label: I18n.tr("Outline thickness")
            from: 1
            to: 4
            stepSize: 1
            value: root.axes.widgetOutlineThickness
            valueLabel: root.axes.widgetOutlineThickness + " px"
            modified: root.axes.widgetOutlineThickness !== BarDefaults.DEFAULTS.widgetOutlineThickness
            onMoved: value => PersonalizationConfig.setBarWidgetOutlineThickness(Math.round(value))
            onResetRequested: PersonalizationConfig.setBarWidgetOutlineThickness(BarDefaults.DEFAULTS.widgetOutlineThickness)
        }

        PreferenceSelect {
            visible: root.axes.widgetStyle !== "flat" && root.axes.widgetOutlineEnabled
            label: I18n.tr("Outline color")
            model: root.outlineColorOptions
            currentValue: root.selectColorValue(root.axes.widgetOutlineColor)
            inputRegionService: PopupInputRegionService
            modified: root.axes.widgetOutlineColor !== BarDefaults.DEFAULTS.widgetOutlineColor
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
            label: I18n.tr("Outline opacity")
            from: 0.1
            to: 1.0
            stepSize: 0.05
            value: root.axes.widgetOutlineOpacity
            valueLabel: Math.round(root.axes.widgetOutlineOpacity * 100) + "%"
            modified: Math.abs(root.axes.widgetOutlineOpacity - BarDefaults.DEFAULTS.widgetOutlineOpacity) > 0.01
            onMoved: value => PersonalizationConfig.setBarWidgetOutlineOpacity(Math.round(value * 100) / 100)
            onResetRequested: PersonalizationConfig.setBarWidgetOutlineOpacity(BarDefaults.DEFAULTS.widgetOutlineOpacity)
        }

        PreferenceToggle {
            text: I18n.tr("Hover highlight")
            subtext: I18n.tr("Show Material ripple tint over capsules on pointer hover")
            checked: root.axes.hoverHighlight
            modified: root.axes.hoverHighlight !== BarDefaults.DEFAULTS.hoverHighlight
            onToggled: checked => PersonalizationConfig.setBarHoverHighlight(checked)
            onResetRequested: PersonalizationConfig.setBarHoverHighlight(BarDefaults.DEFAULTS.hoverHighlight)
        }
    }
}
