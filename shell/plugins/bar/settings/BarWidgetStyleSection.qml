import QtQuick
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import "../../../services/bar/BarDefaults.js" as BarDefaults
import qs.ui.preferences

// Per-widget capsule style overrides (shared with BarLiveEditorWindow).
PreferenceCollapsibleGroup {
    id: root

    property var entry: null
    property var barAxes: PersonalizationConfig.barAxes
    property bool hasStyleOverrides: false
    property int overrideCount: 0
    signal overrideRequested(string key, var value)

    function set(key, value) {
        root.overrideRequested(key, value);
    }
    title: I18n.tr("Style & Appearance")
    subtitle: root.overrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.overrideCount) : (root.hasStyleOverrides ? I18n.tr("Custom style overrides active") : I18n.tr("Using bar defaults"))
    icon: "palette"
    expanded: false

    readonly property var styleColors: [
        {
            value: "",
            label: I18n.tr("Bar default")
        },
        {
            value: "transparent",
            label: I18n.tr("Transparent")
        },
        {
            value: "layer0",
            label: I18n.tr("Background")
        },
        {
            value: "layer1",
            label: I18n.tr("Surface layer")
        },
        {
            value: "surfaceContainer",
            label: I18n.tr("Surface container")
        },
        {
            value: "primaryContainer",
            label: I18n.tr("Primary container")
        },
        {
            value: "secondaryContainer",
            label: I18n.tr("Secondary container")
        },
        {
            value: "tertiaryContainer",
            label: I18n.tr("Tertiary container")
        },
        {
            value: "primary",
            label: I18n.tr("Primary")
        },
        {
            value: "errorContainer",
            label: I18n.tr("Error container")
        },
        {
            value: "outlineVariant",
            label: I18n.tr("Outline variant")
        },
        {
            value: "outline",
            label: I18n.tr("Outline")
        },
        {
            value: "custom",
            label: I18n.tr("Custom")
        }
    ]

    readonly property var inkColors: [
        {
            value: "",
            label: I18n.tr("Bar default")
        },
        {
            value: "onSurface",
            label: I18n.tr("On surface")
        },
        {
            value: "primary",
            label: I18n.tr("Primary")
        },
        {
            value: "secondary",
            label: I18n.tr("Secondary")
        },
        {
            value: "tertiary",
            label: I18n.tr("Tertiary")
        },
        {
            value: "error",
            label: I18n.tr("Error")
        },
        {
            value: "onPrimaryContainer",
            label: I18n.tr("On primary container")
        },
        {
            value: "custom",
            label: I18n.tr("Custom")
        }
    ]

    PreferenceSelect {
        icon: "format_color_fill"
        label: I18n.tr("Background color")
        model: root.styleColors
        currentValue: {
            const c = root.entry?.overrides?.color ?? "";
            return BarDefaults.isCustomColor(String(c)) ? "custom" : String(c);
        }
        inputRegionService: PopupInputRegionService
        modified: !!(root.entry?.overrides?.color !== undefined)
        onSelected: value => {
            const v = String(value);
            if (v === "")
                root.set("color", undefined);
            else if (v === "custom")
                root.set("color", BarDefaults.isCustomColor(String(root.entry?.overrides?.color ?? "")) ? root.entry.overrides.color : "#252b2d");
            else
                root.set("color", v);
        }
        onResetRequested: root.set("color", undefined)
    }

    PreferenceInput {
        visible: BarDefaults.isCustomColor(String(root.entry?.overrides?.color ?? ""))
        label: I18n.tr("Custom background color")
        placeholderText: "#252b2d"
        value: String(root.entry?.overrides?.color ?? "")
        validate: /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/
        errorText: I18n.tr("Hex color, e.g. #252b2d")
        onEditingFinished: value => root.set("color", String(value || "").trim() || undefined)
    }

    PreferenceSelect {
        icon: "format_color_text"
        label: I18n.tr("Text color")
        model: root.inkColors
        currentValue: {
            const c = root.entry?.overrides?.textColor ?? "";
            return BarDefaults.isCustomColor(String(c)) ? "custom" : String(c);
        }
        inputRegionService: PopupInputRegionService
        modified: !!(root.entry?.overrides?.textColor !== undefined)
        onSelected: value => {
            const v = String(value);
            if (v === "")
                root.set("textColor", undefined);
            else if (v === "custom")
                root.set("textColor", BarDefaults.isCustomColor(String(root.entry?.overrides?.textColor ?? "")) ? root.entry.overrides.textColor : "#ffffff");
            else
                root.set("textColor", v);
        }
        onResetRequested: root.set("textColor", undefined)
    }

    PreferenceInput {
        visible: BarDefaults.isCustomColor(String(root.entry?.overrides?.textColor ?? ""))
        label: I18n.tr("Custom text color")
        placeholderText: "#ffffff"
        value: String(root.entry?.overrides?.textColor ?? "")
        validate: /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/
        errorText: I18n.tr("Hex color, e.g. #ffffff")
        onEditingFinished: value => root.set("textColor", String(value || "").trim() || undefined)
    }

    PreferenceSelect {
        icon: "palette"
        label: I18n.tr("Icon color")
        model: root.inkColors
        currentValue: {
            const c = root.entry?.overrides?.iconColor ?? "";
            return BarDefaults.isCustomColor(String(c)) ? "custom" : String(c);
        }
        inputRegionService: PopupInputRegionService
        modified: !!(root.entry?.overrides?.iconColor !== undefined)
        onSelected: value => {
            const v = String(value);
            if (v === "")
                root.set("iconColor", undefined);
            else if (v === "custom")
                root.set("iconColor", BarDefaults.isCustomColor(String(root.entry?.overrides?.iconColor ?? "")) ? root.entry.overrides.iconColor : "#ffffff");
            else
                root.set("iconColor", v);
        }
        onResetRequested: root.set("iconColor", undefined)
    }

    PreferenceInput {
        visible: BarDefaults.isCustomColor(String(root.entry?.overrides?.iconColor ?? ""))
        label: I18n.tr("Custom icon color")
        placeholderText: "#ffffff"
        value: String(root.entry?.overrides?.iconColor ?? "")
        validate: /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/
        errorText: I18n.tr("Hex color, e.g. #ffffff")
        onEditingFinished: value => root.set("iconColor", String(value || "").trim() || undefined)
    }

    PreferenceSlider {
        icon: "tonality"
        label: I18n.tr("Background opacity")
        value: Math.round((root.entry?.overrides?.opacity ?? root.barAxes.widgetTransparency ?? 1) * 100)
        valueLabel: root.entry?.overrides?.opacity === undefined ? I18n.tr("Auto") : Math.round(root.entry.overrides.opacity * 100) + " %"
        from: 0
        to: 100
        stepSize: 1
        modified: root.entry?.overrides?.opacity !== undefined
        onMoved: value => root.set("opacity", Math.round(value) / 100)
        onResetRequested: root.set("opacity", undefined)
    }

    PreferenceSlider {
        icon: "rounded_corner"
        label: I18n.tr("Corner radius")
        value: root.entry?.overrides?.radius ?? -1
        valueLabel: (root.entry?.overrides?.radius ?? -1) < 0 ? I18n.tr("Auto") : Math.round(root.entry.overrides.radius) + " px"
        from: -1
        to: 32
        stepSize: 1
        modified: root.entry?.overrides?.radius !== undefined
        onMoved: value => root.set("radius", Math.round(value) < 0 ? undefined : Math.round(value))
        onResetRequested: root.set("radius", undefined)
    }

    PreferenceSlider {
        icon: "format_size"
        label: I18n.tr("Font size scale")
        value: root.entry?.overrides?.fontScale ?? 1.0
        valueLabel: root.entry?.overrides?.fontScale === undefined ? I18n.tr("Auto") : Math.round(root.entry.overrides.fontScale * 100) + " %"
        from: 0.5
        to: 2.0
        stepSize: 0.05
        modified: root.entry?.overrides?.fontScale !== undefined
        onMoved: value => {
            const snapped = Math.round(value * 20) / 20;
            root.set("fontScale", Math.abs(snapped - 1.0) < 0.01 ? undefined : snapped);
        }
        onResetRequested: root.set("fontScale", undefined)
    }

    PreferenceSlider {
        icon: "apps"
        label: I18n.tr("Icon size scale")
        value: root.entry?.overrides?.iconScale ?? 1.0
        valueLabel: root.entry?.overrides?.iconScale === undefined ? I18n.tr("Auto") : Math.round(root.entry.overrides.iconScale * 100) + " %"
        from: 0.5
        to: 2.0
        stepSize: 0.05
        modified: root.entry?.overrides?.iconScale !== undefined
        onMoved: value => {
            const snapped = Math.round(value * 20) / 20;
            root.set("iconScale", Math.abs(snapped - 1.0) < 0.01 ? undefined : snapped);
        }
        onResetRequested: root.set("iconScale", undefined)
    }

    PreferenceSlider {
        icon: "padding"
        label: I18n.tr("Padding")
        value: root.entry?.overrides?.padding ?? -1
        valueLabel: (root.entry?.overrides?.padding ?? -1) < 0 ? I18n.tr("Auto") : Math.round(root.entry.overrides.padding) + " px"
        from: -1
        to: 24
        stepSize: 1
        modified: root.entry?.overrides?.padding !== undefined
        onMoved: value => root.set("padding", Math.round(value) < 0 ? undefined : Math.round(value))
        onResetRequested: root.set("padding", undefined)
    }

    PreferenceSlider {
        icon: "vertical_align_center"
        label: I18n.tr("Vertical inset")
        value: root.entry?.overrides?.verticalInset ?? -1
        valueLabel: (root.entry?.overrides?.verticalInset ?? -1) < 0 ? I18n.tr("Auto") : Math.round(root.entry.overrides.verticalInset) + " px"
        from: -1
        to: 12
        stepSize: 1
        modified: root.entry?.overrides?.verticalInset !== undefined
        onMoved: value => root.set("verticalInset", Math.round(value) < 0 ? undefined : Math.round(value))
        onResetRequested: root.set("verticalInset", undefined)
    }

    PreferenceSlider {
        icon: "line_weight"
        label: I18n.tr("Border width")
        value: root.entry?.overrides?.borderWidth ?? -1
        valueLabel: (root.entry?.overrides?.borderWidth ?? -1) < 0 ? I18n.tr("Auto") : Math.round(root.entry.overrides.borderWidth) + " px"
        from: -1
        to: 6
        stepSize: 1
        modified: root.entry?.overrides?.borderWidth !== undefined
        onMoved: value => root.set("borderWidth", Math.round(value) < 0 ? undefined : Math.round(value))
        onResetRequested: root.set("borderWidth", undefined)
    }

    PreferenceSelect {
        visible: (root.entry?.overrides?.borderWidth ?? -1) > 0 || ((root.entry?.overrides?.borderWidth ?? -1) < 0 && root.barAxes.widgetOutlineEnabled)
        icon: "border_color"
        label: I18n.tr("Border color")
        model: root.styleColors
        currentValue: {
            const c = root.entry?.overrides?.borderColor ?? "";
            return BarDefaults.isCustomColor(String(c)) ? "custom" : String(c);
        }
        inputRegionService: PopupInputRegionService
        modified: !!(root.entry?.overrides?.borderColor !== undefined)
        onSelected: value => {
            const v = String(value);
            if (v === "")
                root.set("borderColor", undefined);
            else if (v === "custom")
                root.set("borderColor", BarDefaults.isCustomColor(String(root.entry?.overrides?.borderColor ?? "")) ? root.entry.overrides.borderColor : "#6750A4");
            else
                root.set("borderColor", v);
        }
        onResetRequested: root.set("borderColor", undefined)
    }

    PreferenceInput {
        visible: ((root.entry?.overrides?.borderWidth ?? -1) > 0 || ((root.entry?.overrides?.borderWidth ?? -1) < 0 && root.barAxes.widgetOutlineEnabled)) && BarDefaults.isCustomColor(String(root.entry?.overrides?.borderColor ?? ""))
        label: I18n.tr("Custom border color")
        placeholderText: "#6750A4"
        value: String(root.entry?.overrides?.borderColor ?? "")
        validate: /^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/
        errorText: I18n.tr("Hex color, e.g. #6750A4")
        onEditingFinished: value => root.set("borderColor", String(value || "").trim() || undefined)
    }
}
