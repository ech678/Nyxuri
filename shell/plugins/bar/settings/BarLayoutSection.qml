pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.services.surfaces
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences

// Layout tab for Bar settings (original 873da75e structure on Noctalia v5
// orthogonal axes — zero mode locks, zero -1 sentinels, zero Advanced toggle).
ColumnLayout {
    id: root

    readonly property var axes: PersonalizationConfig.barAxes
    readonly property string densityLevel: DensityPresets.currentLevel("bar", root.axes)
    readonly property bool editingMonitor: PersonalizationConfig.selectedMonitorMatch !== ""

    readonly property var edgeOptions: [
        { "value": "top", "label": I18n.tr("Top") },
        { "value": "bottom", "label": I18n.tr("Bottom") },
        { "value": "left", "label": I18n.tr("Left") },
        { "value": "right", "label": I18n.tr("Right") }
    ]

    readonly property var densityOptions: [
        { "value": "mini", "label": I18n.tr("Mini") },
        { "value": "dense", "label": I18n.tr("Dense") },
        { "value": "compact", "label": I18n.tr("Compact") },
        { "value": "comfortable", "label": I18n.tr("Comfortable") },
        { "value": "spacious", "label": I18n.tr("Spacious") }
    ]

    function indexIn(list, value): int {
        for (let i = 0; i < list.length; ++i) {
            if (list[i].value === value)
                return i;
        }
        return -1;
    }

    function isMod(key): bool {
        if (root.editingMonitor)
            return PersonalizationConfig.isAxisOverriddenOnSelectedMonitor(key);
        return JSON.stringify(root.axes[key]) !== JSON.stringify(BarDefaults.defaults[key]);
    }

    readonly property bool formModified: root.isMod("position")
        || root.isMod("marginEdge")
        || root.isMod("marginEnds")
        || root.isMod("radius")
        || (root.axes.marginEdge === 0 && root.isMod("concaveEdgeCorners"))
        || root.isMod("fitContent")

    readonly property bool sizingModified: root.isMod("thickness")
        || root.isMod("scale")
        || root.isMod("fontScale")

    readonly property int spacingOverrideCount: (root.isMod("padding") ? 1 : 0)
        + (root.isMod("widgetSpacing") ? 1 : 0)
        + (root.isMod("marginOppositeEdge") ? 1 : 0)
        + (root.isMod("radiusTopLeft") ? 1 : 0)
        + (root.isMod("radiusTopRight") ? 1 : 0)
        + (root.isMod("radiusBottomLeft") ? 1 : 0)
        + (root.isMod("radiusBottomRight") ? 1 : 0)
        + (root.isMod("screenFrame") ? 1 : 0)
        + (root.axes.screenFrame && root.isMod("frameThickness") ? 1 : 0)
        + (root.axes.screenFrame && root.isMod("frameRadius") ? 1 : 0)
        + (root.isMod("bleedInset") ? 1 : 0)

    spacing: M3Tokens.dp(2)

    // ---- 1. Form & position ----
    PreferenceHeader {
        first: true
        text: I18n.tr("Form & position")
        showReset: root.formModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.resetBarAxis("position");
            PersonalizationConfig.resetBarAxis("marginEdge");
            PersonalizationConfig.resetBarAxis("marginEnds");
            PersonalizationConfig.resetBarAxis("radius");
            PersonalizationConfig.resetBarAxis("concaveEdgeCorners");
            PersonalizationConfig.resetBarAxis("fitContent");
        }
    }

    PreferenceGroup {
        BarSegmentedRow {
            id: edgePicker
            icon: "dock_to_bottom"
            label: I18n.tr("Screen edge")
            model: root.edgeOptions
            selectedIndex: root.indexIn(root.edgeOptions, root.axes.position)
            modified: root.isMod("position")
            onItemClicked: idx => PersonalizationConfig.setBarPosition(String(root.edgeOptions[idx].value))
            onResetRequested: PersonalizationConfig.resetBarAxis("position")

            SettingsSearchAnchor {
                target: edgePicker
                anchorId: "bar.appearance.position"
            }
        }

        PreferenceSlider {
            icon: "padding"
            label: I18n.tr("Edge margin")
            subtext: I18n.tr("0 px attaches flush to the screen edge; > 0 floats the bar")
            from: 0
            to: 64
            stepSize: 1
            value: root.axes.marginEdge
            valueLabel: root.axes.marginEdge + " px"
            modified: root.isMod("marginEdge")
            onMoved: value => PersonalizationConfig.setBarMarginEdge(Math.round(value))
            onResetRequested: PersonalizationConfig.resetBarAxis("marginEdge")
        }

        BarLengthSpecRow {
            icon: "space_bar"
            label: I18n.tr("Ends margin")
            subtext: I18n.tr("Inset along both ends in px or % of screen length")
            value: root.axes.marginEnds
            modified: root.isMod("marginEnds")
            onChanged: val => PersonalizationConfig.setBarMarginEnds(val)
            onResetRequested: PersonalizationConfig.resetBarAxis("marginEnds")
        }

        PreferenceSlider {
            icon: "rounded_corner"
            label: I18n.tr("Corner radius")
            subtext: I18n.tr("Sets all 4 corners; 0 px for sharp edges")
            from: 0
            to: 80
            stepSize: 1
            value: root.axes.radius
            valueLabel: root.axes.radius + " px"
            modified: root.isMod("radius")
            onMoved: value => PersonalizationConfig.setBarRadius(Math.round(value))
            onResetRequested: PersonalizationConfig.resetBarAxis("radius")
        }

        PreferenceToggle {
            visible: root.axes.marginEdge === 0
            icon: "rounded_corner"
            text: I18n.tr("Concave edge corners")
            subtext: I18n.tr("Carves smooth notches when flush against the screen edge")
            checked: root.axes.concaveEdgeCorners !== false
            modified: root.isMod("concaveEdgeCorners")
            onToggled: checked => PersonalizationConfig.setBarConcaveEdgeCorners(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("concaveEdgeCorners")
        }

        PreferenceToggle {
            icon: "fit_screen"
            text: I18n.tr("Fit bar length to content")
            checked: root.axes.fitContent === true
            modified: root.isMod("fitContent")
            onToggled: checked => PersonalizationConfig.setBarFitContent(checked)
            onResetRequested: PersonalizationConfig.resetBarAxis("fitContent")
        }
    }

    // ---- 2. Sizing & rhythm ----
    PreferenceHeader {
        text: I18n.tr("Sizing & rhythm")
        showReset: root.sizingModified
        resetText: I18n.tr("Reset to default")
        onResetRequested: {
            PersonalizationConfig.resetBarAxis("thickness");
            PersonalizationConfig.resetBarAxis("scale");
            PersonalizationConfig.resetBarAxis("fontScale");
        }
    }

    PreferenceGroup {
        BarSegmentedRow {
            icon: "density_medium"
            label: I18n.tr("Quick density")
            subtext: I18n.tr("Sets thickness, padding, spacing, and scale together")
            model: root.densityOptions
            selectedIndex: root.indexIn(root.densityOptions, root.densityLevel)
            selectionRequired: false
            onItemClicked: idx => PersonalizationConfig.applyBarDensityPreset(String(root.densityOptions[idx].value))
        }

        PreferenceSlider {
            icon: (root.axes.position === "left" || root.axes.position === "right") ? "width" : "height"
            label: (root.axes.position === "left" || root.axes.position === "right") ? I18n.tr("Bar width") : I18n.tr("Bar height")
            from: 10
            to: 120
            stepSize: 1
            value: root.axes.thickness
            valueLabel: root.axes.thickness + " px"
            modified: root.isMod("thickness")
            onMoved: value => PersonalizationConfig.setBarThickness(Math.round(value))
            onResetRequested: PersonalizationConfig.resetBarAxis("thickness")
        }

        PreferenceSlider {
            icon: "zoom_in"
            label: I18n.tr("Content scale")
            subtext: I18n.tr("Scales icons, labels, and widgets together")
            from: 0.5
            to: 2.5
            stepSize: 0.05
            value: root.axes.scale
            valueLabel: Math.round(root.axes.scale * 100) + "%"
            modified: root.isMod("scale")
            onMoved: value => PersonalizationConfig.setBarScale(value)
            onResetRequested: PersonalizationConfig.resetBarAxis("scale")
        }

        PreferenceSlider {
            icon: "format_size"
            label: I18n.tr("Font scale")
            subtext: I18n.tr("Text-only multiplier layered over content scale")
            from: 0.5
            to: 2.5
            stepSize: 0.05
            value: root.axes.fontScale
            valueLabel: Math.round(root.axes.fontScale * 100) + "%"
            modified: root.isMod("fontScale")
            onMoved: value => PersonalizationConfig.setBarFontScale(value)
            onResetRequested: PersonalizationConfig.resetBarAxis("fontScale")
        }
    }

    // ---- 3. Fine-grained spacing, corners & frame (collapsed by default) ----
    PreferenceCollapsibleGroup {
        title: I18n.tr("Spacing & padding fine-tuning")
        subtitle: root.spacingOverrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.spacingOverrideCount) : I18n.tr("Using automatic defaults")
        icon: "space_dashboard"
        expanded: false

        bodyComponent: Component {
            PreferenceGroup {
                connectTop: false

                PreferenceSlider {
                    icon: "space_dashboard"
                    label: I18n.tr("Content padding")
                    from: 0
                    to: 80
                    stepSize: 1
                    value: root.axes.padding
                    valueLabel: root.axes.padding + " px"
                    modified: root.isMod("padding")
                    onMoved: value => PersonalizationConfig.setBarPadding(Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("padding")
                }

                PreferenceSlider {
                    icon: "view_week"
                    label: I18n.tr("Widget spacing")
                    from: 0
                    to: 32
                    stepSize: 1
                    value: root.axes.widgetSpacing
                    valueLabel: root.axes.widgetSpacing + " px"
                    modified: root.isMod("widgetSpacing")
                    onMoved: value => PersonalizationConfig.setBarWidgetSpacing(Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("widgetSpacing")
                }

                PreferenceSlider {
                    icon: "expand"
                    label: I18n.tr("Opposite edge margin")
                    subtext: I18n.tr("Extra reserved space on the inward side of the bar")
                    from: 0
                    to: 64
                    stepSize: 1
                    value: root.axes.marginOppositeEdge
                    valueLabel: root.axes.marginOppositeEdge + " px"
                    modified: root.isMod("marginOppositeEdge")
                    onMoved: value => PersonalizationConfig.setBarMarginOppositeEdge(Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("marginOppositeEdge")
                }

                PreferenceSlider {
                    icon: "border_top"
                    label: I18n.tr("Top-left radius")
                    from: 0
                    to: 80
                    stepSize: 1
                    value: root.axes.radiusTopLeft
                    valueLabel: root.axes.radiusTopLeft + " px"
                    modified: root.isMod("radiusTopLeft")
                    onMoved: value => PersonalizationConfig.setBarCornerRadius("radiusTopLeft", Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("radiusTopLeft")
                }

                PreferenceSlider {
                    icon: "border_top"
                    label: I18n.tr("Top-right radius")
                    from: 0
                    to: 80
                    stepSize: 1
                    value: root.axes.radiusTopRight
                    valueLabel: root.axes.radiusTopRight + " px"
                    modified: root.isMod("radiusTopRight")
                    onMoved: value => PersonalizationConfig.setBarCornerRadius("radiusTopRight", Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("radiusTopRight")
                }

                PreferenceSlider {
                    icon: "border_bottom"
                    label: I18n.tr("Bottom-left radius")
                    from: 0
                    to: 80
                    stepSize: 1
                    value: root.axes.radiusBottomLeft
                    valueLabel: root.axes.radiusBottomLeft + " px"
                    modified: root.isMod("radiusBottomLeft")
                    onMoved: value => PersonalizationConfig.setBarCornerRadius("radiusBottomLeft", Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("radiusBottomLeft")
                }

                PreferenceSlider {
                    icon: "border_bottom"
                    label: I18n.tr("Bottom-right radius")
                    from: 0
                    to: 80
                    stepSize: 1
                    value: root.axes.radiusBottomRight
                    valueLabel: root.axes.radiusBottomRight + " px"
                    modified: root.isMod("radiusBottomRight")
                    onMoved: value => PersonalizationConfig.setBarCornerRadius("radiusBottomRight", Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("radiusBottomRight")
                }

                PreferenceToggle {
                    icon: "border_outer"
                    text: I18n.tr("Wrap all 4 screen edges")
                    checked: root.axes.screenFrame === true
                    modified: root.isMod("screenFrame")
                    onToggled: checked => PersonalizationConfig.setBarScreenFrame(checked)
                    onResetRequested: PersonalizationConfig.resetBarAxis("screenFrame")
                }

                PreferenceSlider {
                    visible: root.axes.screenFrame === true
                    icon: "line_weight"
                    label: I18n.tr("Frame thickness")
                    from: 4
                    to: 32
                    stepSize: 1
                    value: root.axes.frameThickness
                    valueLabel: root.axes.frameThickness + " px"
                    modified: root.isMod("frameThickness")
                    onMoved: value => PersonalizationConfig.setBarFrameThickness(Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("frameThickness")
                }

                PreferenceSlider {
                    visible: root.axes.screenFrame === true
                    icon: "rounded_corner"
                    label: I18n.tr("Frame inner radius")
                    from: 0
                    to: 32
                    stepSize: 1
                    value: root.axes.frameRadius
                    valueLabel: root.axes.frameRadius + " px"
                    modified: root.isMod("frameRadius")
                    onMoved: value => PersonalizationConfig.setBarFrameRadius(Math.round(value))
                    onResetRequested: PersonalizationConfig.resetBarAxis("frameRadius")
                }

                PreferenceToggle {
                    icon: "compress"
                    text: I18n.tr("1px bleed inset")
                    subtext: I18n.tr("Prevent fractional-scaling hairline seam between bar and windows")
                    checked: root.axes.bleedInset === true
                    modified: root.isMod("bleedInset")
                    onToggled: checked => PersonalizationConfig.setBarBleedInset(checked)
                    onResetRequested: PersonalizationConfig.resetBarAxis("bleedInset")
                }
            }
        }
    }
}
