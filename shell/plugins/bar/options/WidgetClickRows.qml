import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.ui
import qs.commons.i18n
import qs.ui.preferences

// Shared click-action section for per-widget options pages (D4b). The
// page facade (BarWidgetPage) supplies value()/set()/isModified()/reset()
// and the preset vocabulary — pages stay storage-blind.
PreferenceGroup {
    id: root

    required property var page
    // Show the "default" preset only for widgets with a built-in click
    // behavior worth keeping (the host trims it for passive widgets).
    property bool includeDefault: false

    readonly property bool commandVisible: root.page.value("clickAction") === "command" || root.page.value("middleClickAction") === "command" || root.page.value("rightClickAction") === "command"
    readonly property var actions: root.includeDefault ? root.page.clickActionOptions : root.page.clickActionOptions.filter(option => option.value !== "default")
    readonly property string fallbackAction: root.includeDefault ? "default" : "none"

    PreferenceSelect {
        label: I18n.tr("Left click")
        model: root.actions
        currentValue: root.page.value("clickAction") ?? root.fallbackAction
        inputRegionService: PopupInputRegionService
        modified: root.page.isModified("clickAction")
        onSelected: value => root.page.set("clickAction", String(value))
        onResetRequested: root.page.reset("clickAction")
    }

    PreferenceSelect {
        label: I18n.tr("Middle click")
        model: root.actions
        currentValue: root.page.value("middleClickAction") ?? root.fallbackAction
        inputRegionService: PopupInputRegionService
        modified: root.page.isModified("middleClickAction")
        onSelected: value => root.page.set("middleClickAction", String(value))
        onResetRequested: root.page.reset("middleClickAction")
    }

    PreferenceSelect {
        label: I18n.tr("Right click")
        model: root.actions
        currentValue: root.page.value("rightClickAction") ?? root.fallbackAction
        inputRegionService: PopupInputRegionService
        modified: root.page.isModified("rightClickAction")
        onSelected: value => root.page.set("rightClickAction", String(value))
        onResetRequested: root.page.reset("rightClickAction")
    }

    PreferenceInput {
        visible: root.commandVisible
        label: I18n.tr("Command")
        subtext: I18n.tr("Run as a command, arguments split by spaces")
        placeholderText: "gnome-clocks"
        value: (root.page.value("clickCommand") ?? []).join(" ")
        emptyIsValid: true
        modified: root.page.isModified("clickCommand")
        onEditingFinished: value => {
            const argv = String(value || "").split(/\s+/).filter(part => part.length > 0);
            root.page.set("clickCommand", argv.length > 0 ? argv : undefined);
        }
        onResetRequested: root.page.reset("clickCommand")
    }
}
