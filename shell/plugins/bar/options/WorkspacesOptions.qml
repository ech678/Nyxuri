import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

ColumnLayout {
    id: root

    property var page: null

    readonly property string resolvedStyle: {
        const s = String(root.page.value("style") || "end4");
        return s === "default" ? "end4" : s;
    }
    readonly property bool isEnd4Style: root.resolvedStyle === "end4"
    readonly property bool isPillsStyle: root.resolvedStyle === "pills"

    readonly property var styles: [
        { value: "end4", label: I18n.tr("Connected (end4)") },
        { value: "pills", label: I18n.tr("Pills (Noctalia)") },
        { value: "gnome", label: I18n.tr("GNOME") },
        { value: "dots", label: I18n.tr("Dots") },
        { value: "ticks", label: I18n.tr("Ticks") }
    ]

    readonly property var labelModes: [
        { value: "index", label: I18n.tr("Number") },
        { value: "name", label: I18n.tr("Workspace name") },
        { value: "index+name", label: I18n.tr("Number + name") },
        { value: "none", label: I18n.tr("None") }
    ]

    readonly property var indicatorStyles: [
        { value: "dot", label: I18n.tr("Dot") },
        { value: "icon", label: I18n.tr("Star") }
    ]

    readonly property var numberStyles: [
        { value: "normal", label: I18n.tr("Digits") },
        { value: "han", label: I18n.tr("Chinese numerals") },
        { value: "roman", label: I18n.tr("Roman numerals") }
    ]

    readonly property var colorModes: [
        { value: "theme", label: I18n.tr("Theme") },
        { value: "secondary", label: I18n.tr("Secondary (Noctalia)") },
        { value: "secondaryContainer", label: I18n.tr("Secondary container") },
        { value: "none", label: I18n.tr("None") },
        { value: "custom", label: I18n.tr("Custom") }
    ]

    readonly property var activeColorModes: [
        { value: "theme", label: I18n.tr("Theme") },
        { value: "custom", label: I18n.tr("Custom") }
    ]

    spacing: NexusStyle.padding.large

    PreferenceHeader {
        first: true
        text: I18n.tr("Workspaces")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Style")
            model: root.styles
            currentValue: root.resolvedStyle
            onSelected: value => root.page.set("style", String(value))
        }

        PreferenceSelect {
            label: I18n.tr("Labels")
            model: root.labelModes
            currentValue: String(root.page.value("labelMode") || "index")
            onSelected: value => root.page.set("labelMode", String(value))
        }

        PreferenceSelect {
            label: I18n.tr("Number glyphs")
            visible: String(root.page.value("labelMode") || "index") !== "none"
            model: root.numberStyles
            currentValue: root.page.value("numberStyle")
            onSelected: value => root.page.set("numberStyle", String(value))
        }

        PreferenceToggle {
            text: I18n.tr("Labels only when occupied")
            subtext: I18n.tr("Hide digits on empty workspaces in Pills style")
            visible: root.isPillsStyle
            checked: root.page.value("labelsOnlyWhenOccupied") === true
            onToggled: checked => root.page.set("labelsOnlyWhenOccupied", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Show app icons")
            checked: root.page.value("showAppIcons") === true
            onToggled: checked => root.page.set("showAppIcons", checked)
        }

        PreferenceSlider {
            label: I18n.tr("App icon scale")
            visible: root.page.value("showAppIcons") === true
            from: 0.5
            to: 1.4
            stepSize: 0.05
            value: Number(root.page.value("iconScale"))
            valueLabel: Math.round(Number(root.page.value("iconScale")) * 100) + "%"
            onCommitted: value => root.page.set("iconScale", Math.round(value * 100) / 100)
        }

        PreferenceToggle {
            text: I18n.tr("Monochrome app icons")
            visible: root.page.value("showAppIcons") === true
            checked: root.page.value("monochromeIcons") === true
            onToggled: checked => root.page.set("monochromeIcons", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Always show numbers")
            visible: root.isEnd4Style
            checked: root.page.value("alwaysShowNumbers") !== false
            onToggled: checked => root.page.set("alwaysShowNumbers", checked)
        }

        PreferenceSelect {
            label: I18n.tr("Empty indicator")
            visible: root.isEnd4Style
            model: root.indicatorStyles
            currentValue: root.page.value("indicatorStyle")
            onSelected: value => root.page.set("indicatorStyle", String(value))
        }

        PreferenceToggle {
            text: I18n.tr("Hide empty")
            checked: root.page.value("hideEmpty") === true
            onToggled: checked => root.page.set("hideEmpty", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Follow focused screen")
            checked: root.page.value("followFocusedScreen") === true
            onToggled: checked => root.page.set("followFocusedScreen", checked)
        }

        PreferenceToggle {
            text: I18n.tr("Invert scroll")
            checked: root.page.value("invertScroll") === true
            onToggled: checked => root.page.set("invertScroll", checked)
        }

        PreferenceSlider {
            label: I18n.tr("Shown per page")
            from: 1
            to: 12
            stepSize: 1
            value: Number(root.page.value("shown"))
            valueLabel: String(Math.round(Number(root.page.value("shown"))))
            onCommitted: value => root.page.set("shown", Math.round(value))
        }
    }

    PreferenceHeader {
        visible: root.isPillsStyle
        text: I18n.tr("Pill geometry")
    }

    PreferenceGroup {
        visible: root.isPillsStyle

        PreferenceSlider {
            label: I18n.tr("Pill height ratio")
            from: 0.4
            to: 1.0
            stepSize: 0.05
            value: Number(root.page.value("pillSize"))
            valueLabel: Math.round(Number(root.page.value("pillSize")) * 100) + "%"
            onCommitted: value => root.page.set("pillSize", Math.round(value * 100) / 100)
        }

        PreferenceSlider {
            label: I18n.tr("Active pill elongation")
            from: 1.0
            to: 3.5
            stepSize: 0.1
            value: Number(root.page.value("activePillSize"))
            valueLabel: Number(root.page.value("activePillSize")).toFixed(1) + "×"
            onCommitted: value => root.page.set("activePillSize", Math.round(value * 10) / 10)
        }

        PreferenceSlider {
            label: I18n.tr("Inactive badge width")
            from: 0.6
            to: 1.6
            stepSize: 0.1
            value: Number(root.page.value("inactivePillSize"))
            valueLabel: Number(root.page.value("inactivePillSize")).toFixed(1) + "×"
            onCommitted: value => root.page.set("inactivePillSize", Math.round(value * 10) / 10)
        }
    }

    PreferenceHeader {
        text: I18n.tr("State colors")
        visible: root.isEnd4Style || root.isPillsStyle
    }

    PreferenceGroup {
        visible: root.isEnd4Style || root.isPillsStyle

        PreferenceSelect {
            label: I18n.tr("Active color")
            model: root.activeColorModes
            currentValue: root.page.value("activeColorMode")
            onSelected: value => root.page.set("activeColorMode", String(value))
        }

        PreferenceInput {
            label: I18n.tr("Custom active color")
            subtext: I18n.tr("Hex color (#rrggbb)")
            visible: root.page.value("activeColorMode") === "custom"
            value: String(root.page.value("activeCustomColor") ?? "#6750A4")
            onEditingFinished: text => {
                const trimmed = String(text || "").trim();
                if (/^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(trimmed))
                    root.page.set("activeCustomColor", trimmed);
            }
        }

        PreferenceSelect {
            label: I18n.tr("Occupied color")
            model: root.colorModes
            currentValue: root.page.value("occupiedColorMode")
            onSelected: value => root.page.set("occupiedColorMode", String(value))
        }

        PreferenceInput {
            label: I18n.tr("Custom occupied color")
            subtext: I18n.tr("Hex color (#rrggbb)")
            visible: root.page.value("occupiedColorMode") === "custom"
            value: String(root.page.value("occupiedCustomColor") ?? "#625B71")
            onEditingFinished: text => {
                const trimmed = String(text || "").trim();
                if (/^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(trimmed))
                    root.page.set("occupiedCustomColor", trimmed);
            }
        }

        PreferenceSelect {
            label: I18n.tr("Empty color")
            visible: root.isPillsStyle
            model: root.colorModes
            currentValue: root.page.value("emptyColorMode")
            onSelected: value => root.page.set("emptyColorMode", String(value))
        }

        PreferenceInput {
            label: I18n.tr("Custom empty color")
            subtext: I18n.tr("Hex color (#rrggbb)")
            visible: root.isPillsStyle && root.page.value("emptyColorMode") === "custom"
            value: String(root.page.value("emptyCustomColor") ?? "#49454F")
            onEditingFinished: text => {
                const trimmed = String(text || "").trim();
                if (/^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(trimmed))
                    root.page.set("emptyCustomColor", trimmed);
            }
        }
    }
}
