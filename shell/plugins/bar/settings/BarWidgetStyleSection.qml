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
import qs.ui.preferences

// Per-widget capsule style & typography overrides (original 873da75e collapsible
// drawer shared by BarWidgetPage and BarLiveEditorWindow, using pure M3
// BarColorSpecRow dropdowns and zero Advanced toggle).
PreferenceCollapsibleGroup {
    id: root

    property var entry: null
    property var barAxes: PersonalizationConfig.barAxes
    property bool hasStyleOverrides: false
    property int overrideCount: 0
    signal overrideRequested(string key, var value)

    function ov(key) {
        return root.entry && root.entry.overrides ? root.entry.overrides[key] : undefined;
    }

    function set(key, value) {
        root.overrideRequested(key, value);
    }

    readonly property var fontOptions: [
        { value: "", label: I18n.tr("Inherit bar font") }
    ].concat(FontService.fontOptions || [])

    readonly property var fontWeightOptions: [
        { value: -1, label: I18n.tr("Inherit bar default") },
        { value: 300, label: I18n.tr("Light (300)") },
        { value: 400, label: I18n.tr("Regular (400)") },
        { value: 500, label: I18n.tr("Medium (500)") },
        { value: 600, label: I18n.tr("Semibold (600)") },
        { value: 700, label: I18n.tr("Bold (700)") },
        { value: 800, label: I18n.tr("Extrabold (800)") }
    ]

    title: I18n.tr("Style & Appearance")
    subtitle: root.overrideCount > 0 ? I18n.tr("%1 custom overrides active").arg(root.overrideCount) : (root.hasStyleOverrides ? I18n.tr("Custom style overrides active") : I18n.tr("Using bar defaults"))
    icon: "palette"
    expanded: false

    bodyComponent: Component {
        PreferenceGroup {
            connectTop: false

            BarColorSpecRow {
                icon: "format_color_text"
                label: I18n.tr("Label color")
                colorRole: "foreground"
                value: String(root.ov("color") || "")
                inheritLabel: I18n.tr("Bar default")
                modified: root.ov("color") !== undefined
                onSelected: val => root.set("color", val || undefined)
                onResetRequested: root.set("color", undefined)
            }

            BarColorSpecRow {
                icon: "palette"
                label: I18n.tr("Icon color")
                colorRole: "foreground"
                value: String(root.ov("iconColor") || "")
                inheritLabel: I18n.tr("Follow label")
                modified: root.ov("iconColor") !== undefined
                onSelected: val => root.set("iconColor", val || undefined)
                onResetRequested: root.set("iconColor", undefined)
            }

            PreferenceSelect {
                icon: "pill"
                label: I18n.tr("Show capsule")
                model: [
                    { value: "inherit", label: I18n.tr("Inherit bar default") },
                    { value: "on", label: I18n.tr("Always on") },
                    { value: "off", label: I18n.tr("Off") }
                ]
                currentValue: {
                    const c = root.ov("capsule");
                    if (c === true) return "on";
                    if (c === false) return "off";
                    return "inherit";
                }
                inputRegionService: PopupInputRegionService
                modified: root.ov("capsule") !== undefined
                onSelected: val => {
                    const s = String(val);
                    root.set("capsule", s === "inherit" ? undefined : (s === "on"));
                }
                onResetRequested: root.set("capsule", undefined)
            }

            BarColorSpecRow {
                icon: "format_color_fill"
                label: I18n.tr("Capsule fill")
                colorRole: "surface"
                value: String(root.ov("capsuleFill") || "")
                inheritLabel: I18n.tr("Bar default")
                modified: root.ov("capsuleFill") !== undefined
                onSelected: val => root.set("capsuleFill", val || undefined)
                onResetRequested: root.set("capsuleFill", undefined)
            }

            BarColorSpecRow {
                icon: "format_color_text"
                label: I18n.tr("Capsule foreground")
                colorRole: "foreground"
                value: String(root.ov("capsuleForeground") || "")
                inheritLabel: I18n.tr("Bar default")
                modified: root.ov("capsuleForeground") !== undefined
                onSelected: val => root.set("capsuleForeground", val || undefined)
                onResetRequested: root.set("capsuleForeground", undefined)
            }

            BarColorSpecRow {
                icon: "border_style"
                label: I18n.tr("Capsule border")
                colorRole: "border"
                value: String(root.ov("capsuleBorder") || "")
                inheritLabel: I18n.tr("Bar default")
                modified: root.ov("capsuleBorder") !== undefined
                onSelected: val => root.set("capsuleBorder", val || undefined)
                onResetRequested: root.set("capsuleBorder", undefined)
            }

            PreferenceSlider {
                icon: "line_weight"
                label: I18n.tr("Capsule border width")
                from: -1
                to: 8
                stepSize: 0.5
                value: Number(root.ov("capsuleBorderWidth") ?? -1)
                valueLabel: root.ov("capsuleBorderWidth") === undefined ? I18n.tr("Auto") : (Number(root.ov("capsuleBorderWidth")) + " px")
                modified: root.ov("capsuleBorderWidth") !== undefined
                onMoved: val => root.set("capsuleBorderWidth", val < 0 ? undefined : Math.round(val * 10) / 10)
                onResetRequested: root.set("capsuleBorderWidth", undefined)
            }

            PreferenceSlider {
                icon: "tonality"
                label: I18n.tr("Capsule opacity")
                from: -0.05
                to: 1.0
                stepSize: 0.05
                value: Number(root.ov("capsuleOpacity") ?? -0.05)
                valueLabel: root.ov("capsuleOpacity") === undefined ? I18n.tr("Auto") : Math.round(Number(root.ov("capsuleOpacity")) * 100) + "%"
                modified: root.ov("capsuleOpacity") !== undefined
                onMoved: val => root.set("capsuleOpacity", val < 0 ? undefined : Math.round(val * 100) / 100)
                onResetRequested: root.set("capsuleOpacity", undefined)
            }

            PreferenceSlider {
                icon: "height"
                label: I18n.tr("Capsule thickness")
                from: 0
                to: 1.0
                stepSize: 0.02
                value: Number(root.ov("capsuleThickness") ?? 0)
                valueLabel: root.ov("capsuleThickness") === undefined ? I18n.tr("Auto") : Math.round(Number(root.ov("capsuleThickness")) * 100) + "%"
                modified: root.ov("capsuleThickness") !== undefined
                onMoved: val => root.set("capsuleThickness", val < 0.1 ? undefined : Math.round(val * 100) / 100)
                onResetRequested: root.set("capsuleThickness", undefined)
            }

            PreferenceSlider {
                icon: "rounded_corner"
                label: I18n.tr("Capsule corner radius")
                from: -1
                to: 48
                stepSize: 1
                value: Number(root.ov("capsuleRadius") ?? -1)
                valueLabel: root.ov("capsuleRadius") === undefined ? I18n.tr("Auto") : (Math.round(Number(root.ov("capsuleRadius"))) + " px")
                modified: root.ov("capsuleRadius") !== undefined
                onMoved: val => root.set("capsuleRadius", Math.round(val) < 0 ? undefined : Math.round(val))
                onResetRequested: root.set("capsuleRadius", undefined)
            }

            PreferenceSlider {
                icon: "padding"
                label: I18n.tr("Capsule padding")
                from: -1
                to: 32
                stepSize: 1
                value: Number(root.ov("capsulePadding") ?? -1)
                valueLabel: root.ov("capsulePadding") === undefined ? I18n.tr("Auto") : (Math.round(Number(root.ov("capsulePadding"))) + " px")
                modified: root.ov("capsulePadding") !== undefined
                onMoved: val => root.set("capsulePadding", Math.round(val) < 0 ? undefined : Math.round(val))
                onResetRequested: root.set("capsulePadding", undefined)
            }

            PreferenceSlider {
                icon: "zoom_in"
                label: I18n.tr("Content scale")
                from: 0.5
                to: 2.0
                stepSize: 0.05
                value: Number(root.ov("scale") ?? 1.0)
                valueLabel: root.ov("scale") === undefined ? I18n.tr("Auto") : Math.round(Number(root.ov("scale")) * 100) + "%"
                modified: root.ov("scale") !== undefined
                onMoved: val => {
                    const s = Math.round(val * 20) / 20;
                    root.set("scale", Math.abs(s - 1.0) < 0.01 ? undefined : s);
                }
                onResetRequested: root.set("scale", undefined)
            }

            PreferenceSlider {
                icon: "format_size"
                label: I18n.tr("Font scale")
                from: 0.5
                to: 2.0
                stepSize: 0.05
                value: Number(root.ov("fontScale") ?? 1.0)
                valueLabel: root.ov("fontScale") === undefined ? I18n.tr("Auto") : Math.round(Number(root.ov("fontScale")) * 100) + "%"
                modified: root.ov("fontScale") !== undefined
                onMoved: val => {
                    const s = Math.round(val * 20) / 20;
                    root.set("fontScale", Math.abs(s - 1.0) < 0.01 ? undefined : s);
                }
                onResetRequested: root.set("fontScale", undefined)
            }

            PreferenceSelect {
                icon: "font_download"
                label: I18n.tr("Font family")
                model: root.fontOptions
                currentValue: String(root.ov("fontFamily") || "")
                inputRegionService: PopupInputRegionService
                modified: root.ov("fontFamily") !== undefined
                onSelected: val => root.set("fontFamily", String(val) || undefined)
                onResetRequested: root.set("fontFamily", undefined)
            }

            PreferenceSelect {
                icon: "format_bold"
                label: I18n.tr("Font weight")
                model: root.fontWeightOptions
                currentValue: Number(root.ov("fontWeight") ?? -1)
                inputRegionService: PopupInputRegionService
                modified: root.ov("fontWeight") !== undefined
                onSelected: val => root.set("fontWeight", Number(val) < 0 ? undefined : Number(val))
                onResetRequested: root.set("fontWeight", undefined)
            }
        }
    }
}
