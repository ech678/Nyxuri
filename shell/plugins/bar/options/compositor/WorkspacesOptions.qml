import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import "../../common/lib/BarColorHelper.js" as BarColorHelper
import qs.ui.preferences

ColumnLayout {
    id: root

    property var page: null

    readonly property string resolvedStyle: {
        const s = String(root.page.value("style") || "end4");
        return s === "default" ? "end4" : s;
    }
    readonly property bool isEnd4Style: root.resolvedStyle === "end4"
    readonly property bool isPillsStyle: root.resolvedStyle === "pills"
    readonly property bool supportsLabels: root.isEnd4Style || root.isPillsStyle
    readonly property string resolvedLabelMode: String(root.page.value("labelMode") || "index")

    readonly property var styles: [
        {
            value: "end4",
            label: I18n.tr("Connected (end4)")
        },
        {
            value: "pills",
            label: I18n.tr("Pills (Noctalia)")
        },
        {
            value: "gnome",
            label: I18n.tr("GNOME")
        },
        {
            value: "dots",
            label: I18n.tr("Dots")
        },
        {
            value: "ticks",
            label: I18n.tr("Ticks")
        }
    ]

    readonly property var labelModes: [
        {
            value: "index",
            label: I18n.tr("Number")
        },
        {
            value: "name",
            label: I18n.tr("Workspace name")
        },
        {
            value: "index+name",
            label: I18n.tr("Number + name")
        },
        {
            value: "none",
            label: I18n.tr("None")
        }
    ]

    readonly property var indicatorStyles: [
        {
            value: "dot",
            label: I18n.tr("Dot")
        },
        {
            value: "icon",
            label: I18n.tr("Star")
        }
    ]

    readonly property var numberStyles: [
        {
            value: "normal",
            label: I18n.tr("Digits")
        },
        {
            value: "han",
            label: I18n.tr("Chinese numerals")
        },
        {
            value: "roman",
            label: I18n.tr("Roman numerals")
        }
    ]

    readonly property var colorModes: [
        {
            value: "theme",
            label: I18n.tr("Theme")
        },
        {
            value: "secondary",
            label: I18n.tr("Secondary (Noctalia)")
        },
        {
            value: "secondaryContainer",
            label: I18n.tr("Secondary container")
        },
        {
            value: "none",
            label: I18n.tr("None")
        },
        {
            value: "custom",
            label: I18n.tr("Custom")
        }
    ]

    readonly property var activeColorModes: [
        {
            value: "theme",
            label: I18n.tr("Theme")
        },
        {
            value: "custom",
            label: I18n.tr("Custom")
        }
    ]

    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        first: true
        text: I18n.tr("Workspaces")
    }

    PreferenceGroup {
        PreferenceSelect {
            label: I18n.tr("Style")
            model: root.styles
            currentValue: root.resolvedStyle
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("style")
            onSelected: value => root.page.set("style", String(value))
            onResetRequested: root.page.reset("style")
        }

        PreferenceSelect {
            label: I18n.tr("Labels")
            visible: root.supportsLabels
            model: root.labelModes
            currentValue: root.resolvedLabelMode
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("labelMode")
            onSelected: value => root.page.set("labelMode", String(value))
            onResetRequested: root.page.reset("labelMode")
        }

        PreferenceSelect {
            label: I18n.tr("Number glyphs")
            visible: root.supportsLabels && root.resolvedLabelMode !== "none"
            model: root.numberStyles
            currentValue: root.page.value("numberStyle")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("numberStyle")
            onSelected: value => root.page.set("numberStyle", String(value))
            onResetRequested: root.page.reset("numberStyle")
        }

        PreferenceToggle {
            text: I18n.tr("Labels only when occupied")
            subtext: I18n.tr("Hide digits on empty workspaces in Pills style")
            visible: root.isPillsStyle
            checked: root.page.value("labelsOnlyWhenOccupied") === true
            modified: root.page.isModified("labelsOnlyWhenOccupied")
            onToggled: checked => root.page.set("labelsOnlyWhenOccupied", checked)
            onResetRequested: root.page.reset("labelsOnlyWhenOccupied")
        }

        PreferenceToggle {
            text: I18n.tr("Show app icons")
            checked: root.page.value("showAppIcons") === true
            modified: root.page.isModified("showAppIcons")
            onToggled: checked => root.page.set("showAppIcons", checked)
            onResetRequested: root.page.reset("showAppIcons")
        }

        PreferenceSlider {
            label: I18n.tr("App icon scale")
            visible: root.page.value("showAppIcons") === true
            from: 0.5
            to: 1.4
            stepSize: 0.05
            value: Number(root.page.value("iconScale"))
            valueLabel: Math.round(Number(root.page.value("iconScale")) * 100) + "%"
            modified: root.page.isModified("iconScale")
            onMoved: value => root.page.set("iconScale", Math.round(value * 100) / 100)
            onResetRequested: root.page.reset("iconScale")
        }

        PreferenceToggle {
            text: I18n.tr("Monochrome app icons")
            visible: root.page.value("showAppIcons") === true
            checked: root.page.value("monochromeIcons") === true
            modified: root.page.isModified("monochromeIcons")
            onToggled: checked => root.page.set("monochromeIcons", checked)
            onResetRequested: root.page.reset("monochromeIcons")
        }

        PreferenceToggle {
            text: I18n.tr("Always show numbers")
            visible: root.isEnd4Style && root.resolvedLabelMode !== "none"
            checked: root.page.value("alwaysShowNumbers") !== false
            modified: root.page.isModified("alwaysShowNumbers")
            onToggled: checked => root.page.set("alwaysShowNumbers", checked)
            onResetRequested: root.page.reset("alwaysShowNumbers")
        }

        PreferenceSelect {
            label: I18n.tr("Empty indicator")
            visible: root.isEnd4Style
            model: root.indicatorStyles
            currentValue: root.page.value("indicatorStyle")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("indicatorStyle")
            onSelected: value => root.page.set("indicatorStyle", String(value))
            onResetRequested: root.page.reset("indicatorStyle")
        }

        PreferenceToggle {
            text: I18n.tr("Hide empty")
            checked: root.page.value("hideEmpty") === true
            modified: root.page.isModified("hideEmpty")
            onToggled: checked => root.page.set("hideEmpty", checked)
            onResetRequested: root.page.reset("hideEmpty")
        }

        PreferenceToggle {
            text: I18n.tr("Follow focused screen")
            checked: root.page.value("followFocusedScreen") === true
            modified: root.page.isModified("followFocusedScreen")
            onToggled: checked => root.page.set("followFocusedScreen", checked)
            onResetRequested: root.page.reset("followFocusedScreen")
        }

        PreferenceToggle {
            text: I18n.tr("Invert scroll")
            checked: root.page.value("invertScroll") === true
            modified: root.page.isModified("invertScroll")
            onToggled: checked => root.page.set("invertScroll", checked)
            onResetRequested: root.page.reset("invertScroll")
        }

        PreferenceSlider {
            label: I18n.tr("Shown per page")
            from: 1
            to: 12
            stepSize: 1
            value: Number(root.page.value("shown"))
            valueLabel: String(Math.round(Number(root.page.value("shown"))))
            modified: root.page.isModified("shown")
            onMoved: value => root.page.set("shown", Math.round(value))
            onResetRequested: root.page.reset("shown")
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
            modified: root.page.isModified("pillSize")
            onMoved: value => root.page.set("pillSize", Math.round(value * 100) / 100)
            onResetRequested: root.page.reset("pillSize")
        }

        PreferenceSlider {
            label: I18n.tr("Active pill elongation")
            from: 1.0
            to: 3.5
            stepSize: 0.1
            value: Number(root.page.value("activePillSize"))
            valueLabel: Number(root.page.value("activePillSize")).toFixed(1) + "×"
            modified: root.page.isModified("activePillSize")
            onMoved: value => root.page.set("activePillSize", Math.round(value * 10) / 10)
            onResetRequested: root.page.reset("activePillSize")
        }

        PreferenceSlider {
            label: I18n.tr("Inactive badge width")
            from: 0.6
            to: 1.6
            stepSize: 0.1
            value: Number(root.page.value("inactivePillSize"))
            valueLabel: Number(root.page.value("inactivePillSize")).toFixed(1) + "×"
            modified: root.page.isModified("inactivePillSize")
            onMoved: value => root.page.set("inactivePillSize", Math.round(value * 10) / 10)
            onResetRequested: root.page.reset("inactivePillSize")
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
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("activeColorMode")
            onSelected: value => root.page.set("activeColorMode", String(value))
            onResetRequested: root.page.reset("activeColorMode")
        }

        PreferenceInput {
            label: I18n.tr("Custom active color")
            subtext: I18n.tr("Hex color (#rrggbb)")
            visible: root.page.value("activeColorMode") === "custom"
            value: String(root.page.value("activeCustomColor") ?? "#6750A4")
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #6750A4")
            modified: root.page.isModified("activeCustomColor")
            onEditingFinished: text => {
                const trimmed = String(text || "").trim();
                if (BarColorHelper.isCustomColor(trimmed))
                    root.page.set("activeCustomColor", trimmed);
            }
            onResetRequested: root.page.reset("activeCustomColor")
        }

        PreferenceSelect {
            label: I18n.tr("Occupied color")
            model: root.colorModes
            currentValue: root.page.value("occupiedColorMode")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("occupiedColorMode")
            onSelected: value => root.page.set("occupiedColorMode", String(value))
            onResetRequested: root.page.reset("occupiedColorMode")
        }

        PreferenceInput {
            label: I18n.tr("Custom occupied color")
            subtext: I18n.tr("Hex color (#rrggbb)")
            visible: root.page.value("occupiedColorMode") === "custom"
            value: String(root.page.value("occupiedCustomColor") ?? "#625B71")
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #625B71")
            modified: root.page.isModified("occupiedCustomColor")
            onEditingFinished: text => {
                const trimmed = String(text || "").trim();
                if (BarColorHelper.isCustomColor(trimmed))
                    root.page.set("occupiedCustomColor", trimmed);
            }
            onResetRequested: root.page.reset("occupiedCustomColor")
        }

        PreferenceSelect {
            label: I18n.tr("Empty color")
            visible: root.isPillsStyle
            model: root.colorModes
            currentValue: root.page.value("emptyColorMode")
            inputRegionService: PopupInputRegionService
            modified: root.page.isModified("emptyColorMode")
            onSelected: value => root.page.set("emptyColorMode", String(value))
            onResetRequested: root.page.reset("emptyColorMode")
        }

        PreferenceInput {
            label: I18n.tr("Custom empty color")
            subtext: I18n.tr("Hex color (#rrggbb)")
            visible: root.isPillsStyle && root.page.value("emptyColorMode") === "custom"
            value: String(root.page.value("emptyCustomColor") ?? "#49454F")
            validate: BarColorHelper.HEX_REGEX
            errorText: I18n.tr("Hex color, e.g. #49454F")
            modified: root.page.isModified("emptyCustomColor")
            onEditingFinished: text => {
                const trimmed = String(text || "").trim();
                if (BarColorHelper.isCustomColor(trimmed))
                    root.page.set("emptyCustomColor", trimmed);
            }
            onResetRequested: root.page.reset("emptyCustomColor")
        }
    }
}
