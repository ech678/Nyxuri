import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// CustomButton entry options (D4i, argv-only commands — never spawns a shell).
ColumnLayout {
    id: root

    property var page: null

    readonly property var hideModes: [
        {
            value: "alwaysExpanded",
            label: I18n.tr("Expanded when non-empty")
        },
        {
            value: "alwaysShow",
            label: I18n.tr("Expand on hover")
        },
        {
            value: "expandWithOutput",
            label: I18n.tr("Expand when command outputs")
        },
        {
            value: "hideWhenEmpty",
            label: I18n.tr("Hide when empty")
        }
    ]

    function joinArgv(arr) {
        return Array.isArray(arr) ? arr.join(" ") : "";
    }

    function parseArgv(raw) {
        const trimmed = String(raw || "").trim();
        if (trimmed === "")
            return undefined;
        return trimmed.split(/\s+/).filter(s => s.length > 0);
    }

    spacing: 0

    PreferenceHeader {
        first: true
        text: I18n.tr("Custom button")
    }

    PreferenceInput {
        first: true
        label: I18n.tr("Icon name")
        placeholderText: "terminal"
        value: root.page.value("icon") ?? ""
        emptyIsValid: true
        onEditingFinished: value => root.page.set("icon", String(value || "").trim() || undefined)
    }

    PreferenceInput {
        label: I18n.tr("Label text")
        placeholderText: I18n.tr("Optional static text")
        value: root.page.value("textCollapse") ?? ""
        emptyIsValid: true
        onEditingFinished: value => root.page.set("textCollapse", String(value || "").trim() || undefined)
    }

    PreferenceSelect {
        label: I18n.tr("Display mode")
        model: root.hideModes
        currentValue: root.page.value("hideMode")
        inputRegionService: PopupInputRegionService
        onSelected: value => root.page.set("hideMode", String(value) === "alwaysExpanded" ? undefined : String(value))
    }

    PreferenceSlider {
        last: true
        label: I18n.tr("Maximum text length")
        value: root.page.value("maxTextLength")
        valueLabel: String(Math.round(root.page.value("maxTextLength")))
        from: 4
        to: 48
        stepSize: 2
        onMoved: value => root.page.set("maxTextLength", Math.round(value) === 16 ? undefined : Math.round(value))
    }

    PreferenceHeader {
        text: I18n.tr("Command & telemetry (argv)")
    }

    PreferenceInput {
        first: true
        label: I18n.tr("Telemetry argv command")
        subtext: I18n.tr("Space-separated binary and flags executed directly")
        placeholderText: "echo ok"
        value: root.joinArgv(root.page.value("textCommand"))
        emptyIsValid: true
        onEditingFinished: value => root.page.set("textCommand", root.parseArgv(value))
    }

    PreferenceToggle {
        text: I18n.tr("Parse JSON output")
        checked: root.page.value("parseJson")
        onToggled: checked => root.page.set("parseJson", checked || undefined)
    }

    PreferenceInput {
        visible: root.page.value("parseJson")
        label: I18n.tr("JSON field key")
        placeholderText: "text"
        value: root.page.value("textKey") ?? ""
        emptyIsValid: true
        onEditingFinished: value => root.page.set("textKey", String(value || "").trim() || undefined)
    }

    PreferenceSlider {
        label: I18n.tr("Refresh interval")
        value: root.page.value("textIntervalMs")
        valueLabel: (Math.round(root.page.value("textIntervalMs") / 1000)) + " s"
        from: 1000
        to: 60000
        stepSize: 1000
        onMoved: value => root.page.set("textIntervalMs", Math.round(value) === 5000 ? undefined : Math.round(value))
    }

    PreferenceInput {
        label: I18n.tr("Middle click command")
        placeholderText: "notify-send middle"
        value: root.joinArgv(root.page.value("middleClickCommand"))
        emptyIsValid: true
        onEditingFinished: value => root.page.set("middleClickCommand", root.parseArgv(value))
    }

    PreferenceInput {
        label: I18n.tr("Right click command")
        placeholderText: "notify-send right"
        value: root.joinArgv(root.page.value("rightClickCommand"))
        emptyIsValid: true
        onEditingFinished: value => root.page.set("rightClickCommand", root.parseArgv(value))
    }

    PreferenceInput {
        label: I18n.tr("Scroll up command")
        placeholderText: ""
        value: root.joinArgv(root.page.value("wheelUpCommand"))
        emptyIsValid: true
        onEditingFinished: value => root.page.set("wheelUpCommand", root.parseArgv(value))
    }

    PreferenceInput {
        last: true
        label: I18n.tr("Scroll down command")
        placeholderText: ""
        value: root.joinArgv(root.page.value("wheelDownCommand"))
        emptyIsValid: true
        onEditingFinished: value => root.page.set("wheelDownCommand", root.parseArgv(value))
    }

    PreferenceHeader {
        text: I18n.tr("Actions")
    }

    WidgetClickRows {
        Layout.fillWidth: true
        page: root.page
        includeDefault: true
    }
}
