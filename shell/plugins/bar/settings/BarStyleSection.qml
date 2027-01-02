pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.services.shell
import qs.services.surfaces
import qs.services.theme
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// Style tab for Bar settings (original 873da75e structure on Noctalia v5
// orthogonal axes + pure M3 BarColorSpecRow dropdowns, zero Advanced toggle).
ColumnLayout {
    id: root

    readonly property var axes: PersonalizationConfig.barAxes
    readonly property bool editingMonitor: PersonalizationConfig.selectedMonitorMatch !== ""

    readonly property var presetOptions: [
        { "value": "nyxuriDefault", "label": I18n.tr("Nyxuri Default") },
        { "value": "noctaliaMinimal", "label": I18n.tr("Noctalia Minimal") },
        { "value": "noctaliaFlushConcave", "label": I18n.tr("Flush Concave") }
    ]

    readonly property var capsuleJoinOptions: [
        { "value": "separate", "label": I18n.tr("Separate") },
        { "value": "fused", "label": I18n.tr("Fused") }
    ]

    readonly property var barFontOptions: [
        { "value": "", "label": I18n.tr("Shell UI font") }
    ].concat(FontService.fontOptions || [])

    readonly property var barFontWeightOptions: [
        { "value": -1, "label": I18n.tr("Shell default") },
        { "value": 300, "label": I18n.tr("Light (300)") },
        { "value": 400, "label": I18n.tr("Regular (400)") },
        { "value": 500, "label": I18n.tr("Medium (500)") },
        { "value": 600, "label": I18n.tr("Semibold (600)") },
        { "value": 700, "label": I18n.tr("Bold (700)") },
        { "value": 800, "label": I18n.tr("Extrabold (800)") }
    ]

    readonly property int matchingPresetIndex: {
        const a = root.axes;
        if (!a)
            return -1;
        for (let i = 0; i < root.presetOptions.length; ++i) {
            const preset = BarDefaults.presetById(String(root.presetOptions[i].value));
            if (!preset || !preset.axes)
                continue;
            const p = preset.axes;
            if (a.splitSections === p.splitSections
                && a.marginEdge === p.marginEdge
                && JSON.stringify(a.marginEnds) === JSON.stringify(p.marginEnds)
                && a.concaveEdgeCorners === p.concaveEdgeCorners
                && a.capsule === p.capsule
                && a.capsuleJoin === p.capsuleJoin
                && a.capsuleTint === p.capsuleTint) {
                return i;
            }
        }
        return -1;
    }

    function isMod(key): bool {
        if (root.editingMonitor)
            return PersonalizationConfig.isAxisOverriddenOnSelectedMonitor(key);
        return JSON.stringify(root.axes[key]) !== JSON.stringify(BarDefaults.defaults[key]);
    }

    readonly property bool canvasModified: root.isMod("splitSections")
        || root.isMod("backgroundOpacity")
        || (CompositorDriver.supportsBlurRegions && root.isMod("blurEnabled"))

    readonly property int canvasDetailOverrideCount: (root.isMod("surfaceColor") ? 1 : 0)
        + (root.isMod("shadow") ? 1 : 0)
        + (root.axes.shadow && root.isMod("shadowOpacity") ? 1 : 0)
        + (root.isMod("borderWidth") ? 1 : 0)
        + (root.axes.borderWidth > 0 && root.isMod("border") ? 1 : 0)

    readonly property bool capsulesModified: root.isMod("capsule")
        || root.isMod("capsuleJoin")
        || root.isMod("capsuleTint")
        || root.isMod("capsuleOpacity")
        || root.isMod("hoverHighlight")
        || root.isMod("showTooltip")

    readonly property int capsuleDetailOverrideCount: (root.isMod("capsuleFill") ? 1 : 0)
        + (root.isMod("capsuleForeground") ? 1 : 0)
        + (root.isMod("capsuleBorder") ? 1 : 0)
        + (root.axes.capsuleBorder !== "" && root.isMod("capsuleBorderWidth") ? 1 : 0)
        + (root.isMod("capsuleThickness") ? 1 : 0)
        + (root.isMod("capsuleRadius") ? 1 : 0)
        + (root.isMod("capsulePadding") ? 1 : 0)
        + (root.isMod("widgetColor") ? 1 : 0)
        + (root.isMod("widgetIconColor") ? 1 : 0)

    readonly property int typographyOverrideCount: (root.isMod("fontFamily") ? 1 : 0)
        + (root.isMod("fontWeight") ? 1 : 0)

    spacing: M3Tokens.dp(2)

    // ---- 1. Bar canvas ----
    PreferenceHeader {
        first: true
        text: I18n.tr("Bar canvas")
        showReset: root.canvasModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.resetBarAxis("splitSections");
            PersonalizationConfig.resetBarAxis("backgroundOpacity");
            if (CompositorDriver.supportsBlurRegions)
                PersonalizationConfig.resetBarAxis("blurEnabled");
        }
    }

    PreferenceGroup {
        BarSegmentedRow {
            icon: "auto_awesome"
            label: I18n.tr("Style preset")
            subtext: I18n.tr("Applies a balanced starting point; fine-tune any axis below")
            model: root.presetOptions
            selectedIndex: root.matchingPresetIndex
            selectionRequired: false
            onItemClicked: idx => PersonalizationConfig.applyBarStylePreset(String(root.presetOptions[idx].value))
        }

        PreferenceToggle {
            icon: "view_agenda"
            text: I18n.tr("Split section pills")
            subtext: I18n.tr("On wraps Left/Center/Right separately; Off draws one continuous bar")
            checked: root.axes.splitSections === true
            modified: root.isMod("splitSections")
            onToggled: checked => PersonalizationConfig.setBarSplitSections(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("splitSections")
        }

        PreferenceToggle {
            icon: "opacity"
            text: I18n.tr("Follow theme opacity")
            checked: root.axes.backgroundOpacity < 0
            modified: root.isMod("backgroundOpacity")
            onToggled: checked => PersonalizationConfig.setBarBackgroundOpacity(checked ? -1 : PersonalizationConfig.shellBackgroundOpacity, true)
            onResetRequested: PersonalizationConfig.resetBarAxis("backgroundOpacity")
        }

        PreferenceSlider {
            visible: root.axes.backgroundOpacity >= 0
            icon: "opacity"
            label: I18n.tr("Background opacity")
            subtext: I18n.tr("0% leaves widgets floating directly on the wallpaper")
            from: 0.0
            to: 1.0
            stepSize: 0.01
            value: Math.max(0, root.axes.backgroundOpacity)
            valueLabel: Math.round(Math.max(0, root.axes.backgroundOpacity) * 100) + "%"
            modified: root.isMod("backgroundOpacity")
            onMoved: value => PersonalizationConfig.setBarBackgroundOpacity(value, false)
            onCommitted: value => PersonalizationConfig.setBarBackgroundOpacity(value, true)
            onResetRequested: PersonalizationConfig.resetBarAxis("backgroundOpacity")
        }

        PreferenceToggle {
            visible: CompositorDriver.supportsBlurRegions
            icon: "blur_on"
            text: I18n.tr("Compositor blur")
            subtext: BlurService.enabled ? "" : I18n.tr("Enable background blur in Theme first")
            enabled: BlurService.enabled
            checked: root.axes.blurEnabled === true
            modified: root.isMod("blurEnabled")
            onToggled: checked => PersonalizationConfig.setBarBlurEnabled(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("blurEnabled")
        }
    }

    PreferenceCollapsibleGroup {
        title: I18n.tr("Surface color, corners, border & shadow")
        subtitle: root.canvasDetailOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.canvasDetailOverrideCount) : I18n.tr("Using bar defaults")
        icon: "format_paint"
        expanded: false

        bodyComponent: Component {
            PreferenceGroup {
                connectTop: false

                BarColorSpecRow {
                    icon: "format_paint"
                    label: I18n.tr("Surface color")
                    colorRole: "surface"
                    value: root.axes.surfaceColor
                    inheritLabel: I18n.tr("Theme base")
                    modified: root.isMod("surfaceColor")
                    onSelected: val => PersonalizationConfig.setBarSurfaceColor(val || "default")
                    onResetRequested: PersonalizationConfig.resetBarAxis("surfaceColor")
                }

                PreferenceToggle {
                    icon: "shadow"
                    text: I18n.tr("Drop shadow")
                    checked: root.axes.shadow === true
                    modified: root.isMod("shadow")
                    onToggled: checked => PersonalizationConfig.setBarShadow(checked)
                    onResetRequested: PersonalizationConfig.resetBarAxis("shadow")
                }

                PreferenceSlider {
                    visible: root.axes.shadow === true
                    icon: "blur_circular"
                    label: I18n.tr("Shadow opacity")
                    from: 0.05
                    to: 1.0
                    stepSize: 0.05
                    value: root.axes.shadowOpacity
                    valueLabel: Math.round(root.axes.shadowOpacity * 100) + "%"
                    modified: root.isMod("shadowOpacity")
                    onMoved: value => PersonalizationConfig.setBarShadowOpacity(value)
                    onResetRequested: PersonalizationConfig.resetBarAxis("shadowOpacity")
                }

                PreferenceSlider {
                    icon: "line_weight"
                    label: I18n.tr("Border width")
                    from: 0
                    to: 20
                    stepSize: 0.5
                    value: root.axes.borderWidth
                    valueLabel: root.axes.borderWidth === 0 ? I18n.tr("Off") : (root.axes.borderWidth + " px")
                    modified: root.isMod("borderWidth")
                    onMoved: value => PersonalizationConfig.setBarBorderWidth(value)
                    onResetRequested: PersonalizationConfig.resetBarAxis("borderWidth")
                }

                BarColorSpecRow {
                    visible: root.axes.borderWidth > 0
                    icon: "border_style"
                    label: I18n.tr("Border color")
                    colorRole: "border"
                    value: root.axes.border
                    allowInherit: false
                    modified: root.isMod("border")
                    onSelected: val => PersonalizationConfig.setBarBorder(val)
                    onResetRequested: PersonalizationConfig.resetBarAxis("border")
                }
            }
        }
    }

    // ---- 2. Widget capsules ----
    PreferenceHeader {
        text: I18n.tr("Widget capsules")
        showReset: root.capsulesModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.resetBarAxis("capsule");
            PersonalizationConfig.resetBarAxis("capsuleJoin");
            PersonalizationConfig.resetBarAxis("capsuleTint");
            PersonalizationConfig.resetBarAxis("capsuleOpacity");
            PersonalizationConfig.resetBarAxis("hoverHighlight");
            PersonalizationConfig.resetBarAxis("showTooltip");
        }
    }

    PreferenceGroup {
        id: capsulesGroup

        SettingsSearchAnchor {
            target: capsulesGroup
            anchorId: "bar.appearance.capsules"
        }

        PreferenceToggle {
            icon: "pill"
            text: I18n.tr("Show widget capsules")
            checked: root.axes.capsule !== false
            modified: root.isMod("capsule")
            onToggled: checked => PersonalizationConfig.setBarCapsule(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("capsule")
        }

        BarSegmentedRow {
            visible: root.axes.capsule !== false
            icon: "merge_type"
            label: I18n.tr("Capsule join")
            model: root.capsuleJoinOptions
            selectedIndex: root.axes.capsuleJoin === "separate" ? 0 : 1
            modified: root.isMod("capsuleJoin")
            onItemClicked: idx => PersonalizationConfig.setBarCapsuleJoin(String(root.capsuleJoinOptions[idx].value))
            onResetRequested: PersonalizationConfig.resetBarAxis("capsuleJoin")
        }

        PreferenceToggle {
            visible: root.axes.capsule !== false
            icon: "color_lens"
            text: I18n.tr("M3 semantic auto-tint")
            subtext: I18n.tr("Tint pill groups by role while still honoring explicit overrides")
            checked: root.axes.capsuleTint !== false
            modified: root.isMod("capsuleTint")
            onToggled: checked => PersonalizationConfig.setBarCapsuleTint(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("capsuleTint")
        }

        PreferenceSlider {
            visible: root.axes.capsule !== false
            icon: "tonality"
            label: I18n.tr("Capsule opacity")
            from: 0.0
            to: 1.0
            stepSize: 0.01
            value: root.axes.capsuleOpacity
            valueLabel: Math.round(root.axes.capsuleOpacity * 100) + "%"
            modified: root.isMod("capsuleOpacity")
            onMoved: value => PersonalizationConfig.setBarCapsuleOpacity(value)
            onResetRequested: PersonalizationConfig.resetBarAxis("capsuleOpacity")
        }

        PreferenceToggle {
            icon: "touch_app"
            text: I18n.tr("Hover highlight")
            checked: root.axes.hoverHighlight !== false
            modified: root.isMod("hoverHighlight")
            onToggled: checked => PersonalizationConfig.setBarHoverHighlight(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("hoverHighlight")
        }

        PreferenceToggle {
            icon: "tooltip"
            text: I18n.tr("Show widget tooltips")
            checked: root.axes.showTooltip !== false
            modified: root.isMod("showTooltip")
            onToggled: checked => PersonalizationConfig.setBarShowTooltip(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("showTooltip")
        }
    }

    PreferenceCollapsibleGroup {
        title: I18n.tr("Text color & capsule outline")
        subtitle: root.capsuleDetailOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.capsuleDetailOverrideCount) : I18n.tr("Using bar defaults")
        icon: "border_color"
        expanded: false

        bodyComponent: Component {
            PreferenceGroup {
                connectTop: false

                BarColorSpecRow {
                    visible: root.axes.capsule !== false
                    icon: "format_color_fill"
                    label: I18n.tr("Capsule fill")
                    colorRole: "surface"
                    value: root.axes.capsuleFill
                    allowInherit: false
                    modified: root.isMod("capsuleFill")
                    onSelected: val => PersonalizationConfig.setBarCapsuleFill(val)
                    onResetRequested: PersonalizationConfig.resetBarAxis("capsuleFill")
                }

                BarColorSpecRow {
                    visible: root.axes.capsule !== false
                    icon: "format_color_text"
                    label: I18n.tr("Capsule foreground")
                    colorRole: "foreground"
                    value: root.axes.capsuleForeground
                    inheritLabel: I18n.tr("Auto contrast")
                    modified: root.isMod("capsuleForeground")
                    onSelected: val => PersonalizationConfig.setBarCapsuleForeground(val)
                    onResetRequested: PersonalizationConfig.resetBarAxis("capsuleForeground")
                }

                BarColorSpecRow {
                    visible: root.axes.capsule !== false
                    icon: "border_style"
                    label: I18n.tr("Capsule border")
                    colorRole: "border"
                    value: root.axes.capsuleBorder
                    inheritLabel: I18n.tr("None")
                    modified: root.isMod("capsuleBorder")
                    onSelected: val => PersonalizationConfig.setBarCapsuleBorder(val)
                    onResetRequested: PersonalizationConfig.resetBarAxis("capsuleBorder")
                }

                PreferenceSlider {
                    visible: root.axes.capsule !== false && root.axes.capsuleBorder !== ""
                    icon: "line_weight"
                    label: I18n.tr("Capsule border width")
                    from: 0
                    to: 8
                    stepSize: 0.5
                    value: root.axes.capsuleBorderWidth
                    valueLabel: root.axes.capsuleBorderWidth + " px"
                    modified: root.isMod("capsuleBorderWidth")
                    onMoved: value => PersonalizationConfig.setBarCapsuleBorderWidth(value)
                    onResetRequested: PersonalizationConfig.resetBarAxis("capsuleBorderWidth")
                }

                PreferenceSlider {
                    visible: root.axes.capsule !== false
                    icon: "height"
                    label: I18n.tr("Capsule thickness")
                    from: 0.1
                    to: 1.0
                    stepSize: 0.02
                    value: root.axes.capsuleThickness
                    valueLabel: Math.round(root.axes.capsuleThickness * 100) + "%"
                    modified: root.isMod("capsuleThickness")
                    onMoved: value => PersonalizationConfig.setBarCapsuleThickness(value)
                    onResetRequested: PersonalizationConfig.resetBarAxis("capsuleThickness")
                }

                PreferenceSlider {
                    visible: root.axes.capsule !== false
                    icon: "rounded_corner"
                    label: I18n.tr("Capsule corner radius")
                    from: -1
                    to: 48
                    stepSize: 1
                    value: root.axes.capsuleRadius === null ? -1 : root.axes.capsuleRadius
                    valueLabel: root.axes.capsuleRadius === null ? I18n.tr("Auto pill") : (root.axes.capsuleRadius + " px")
                    modified: root.isMod("capsuleRadius")
                    onMoved: value => PersonalizationConfig.setBarCapsuleRadius(Math.round(value) < 0 ? null : Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("capsuleRadius")
                }

                PreferenceSlider {
                    visible: root.axes.capsule !== false
                    icon: "padding"
                    label: I18n.tr("Capsule padding")
                    from: 0
                    to: 48
                    stepSize: 1
                    value: root.axes.capsulePadding
                    valueLabel: root.axes.capsulePadding + " px"
                    modified: root.isMod("capsulePadding")
                    onMoved: value => PersonalizationConfig.setBarCapsulePadding(Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("capsulePadding")
                }

                BarColorSpecRow {
                    icon: "format_color_text"
                    label: I18n.tr("Global label color")
                    colorRole: "foreground"
                    value: root.axes.widgetColor
                    inheritLabel: I18n.tr("Auto contrast")
                    modified: root.isMod("widgetColor")
                    onSelected: val => PersonalizationConfig.setBarWidgetColor(val)
                    onResetRequested: PersonalizationConfig.resetBarAxis("widgetColor")
                }

                BarColorSpecRow {
                    icon: "palette"
                    label: I18n.tr("Global icon color")
                    colorRole: "foreground"
                    value: root.axes.widgetIconColor
                    inheritLabel: I18n.tr("Follow label")
                    modified: root.isMod("widgetIconColor")
                    onSelected: val => PersonalizationConfig.setBarWidgetIconColor(val)
                    onResetRequested: PersonalizationConfig.resetBarAxis("widgetIconColor")
                }
            }
        }
    }

    // ---- 3. Typography (collapsed by default) ----
    PreferenceCollapsibleGroup {
        title: I18n.tr("Typography")
        subtitle: root.typographyOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.typographyOverrideCount) : I18n.tr("Following shell UI font")
        icon: "font_download"
        expanded: false

        bodyComponent: Component {
            PreferenceGroup {
                connectTop: false

                PreferenceSelect {
                    icon: "font_download"
                    label: I18n.tr("Font family")
                    model: root.barFontOptions
                    currentValue: String(root.axes.fontFamily || "")
                    searchable: true
                    inputRegionService: PopupInputRegionService
                    modified: root.isMod("fontFamily")
                    onSelected: val => PersonalizationConfig.setBarFontFamily(String(val))
                    onResetRequested: PersonalizationConfig.resetBarAxis("fontFamily")
                }

                PreferenceSelect {
                    icon: "format_bold"
                    label: I18n.tr("Font weight")
                    model: root.barFontWeightOptions
                    currentValue: Number(root.axes.fontWeight ?? -1)
                    inputRegionService: PopupInputRegionService
                    modified: root.isMod("fontWeight")
                    onSelected: val => PersonalizationConfig.setBarFontWeight(Number(val))
                    onResetRequested: PersonalizationConfig.resetBarAxis("fontWeight")
                }
            }
        }
    }
}
