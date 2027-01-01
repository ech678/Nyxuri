pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services
import qs.services.shell
import qs.commons.i18n
import qs.ui.preferences
import qs.ui.containers

// SchemaSettingsPage — the generic renderer for manifest-declared settings
// controls (S0-3b). A route with `controls` instead of `source` has no page
// of its own: the host renders the descriptor list with the ui/ atom suite
// and persists values through the PluginSettings store ("<pluginId>.<key>").
// The page host injects `settingsRoute` (the route id) after load; without
// it the page stays empty rather than guessing.
NexusPageBase {
    id: root

    // Injected by the settings page host (SettingsPageHost's loader).
    property string settingsRoute: ""

    readonly property var route: settingsRoute ? SpotlightCatalog.route(settingsRoute) : null
    readonly property var controls: route && route.controls ? route.controls : []
    readonly property string pluginId: route ? route.pluginId : ""

    title: route ? I18n.tr(route.sourceTitle || route.title, route.context) : ""

    function controlTitle(control) {
        return I18n.tr(control.title, root.route ? root.route.context : "ControlCenterWindow");
    }

    function controlSubtext(control) {
        return control.description && root.route ? I18n.tr(control.description, root.route.context) : "";
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: M3Tokens.dp(2)

        Repeater {
            model: root.controls

            delegate: Loader {
                id: controlLoader

                required property var modelData
                required property int index

                Layout.fillWidth: true
                asynchronous: true

                sourceComponent: {
                    switch (controlLoader.modelData.type) {
                    case "switch":
                        return switchRow;
                    case "select":
                        return selectRow;
                    case "slider":
                        return sliderRow;
                    case "spin":
                        return spinRow;
                    default:
                        return textRow;
                    }
                }
                onLoaded: {
                    if (item) {
                        item.control = controlLoader.modelData;
                        item.rowIndex = controlLoader.index;
                    }
                }
            }
        }

        InlineStatusBanner {
            Layout.fillWidth: true
            Layout.topMargin: 6
            visible: PluginSettings.saveError !== "" || PluginSettings.degraded
            tone: "error"
            message: PluginSettings.saveError !== "" ? I18n.tr("Plugin settings could not be saved") : I18n.tr("The plugin settings file is unreadable; changes are not being saved")
            PopupToolTip {
                extraVisibleCondition: schemaSettingsErrorHover.hovered
                text: PluginSettings.saveError !== "" ? PluginSettings.saveError : I18n.tr("The plugin settings file is unreadable; changes are not being saved")
            }
            HoverHandler {
                id: schemaSettingsErrorHover
            }
        }

        // Row atoms weld into one connected group per page: first/last bend
        // the corners, everything between stays flush.
        Component {
            id: switchRow

            PreferenceToggle {
                property var control
                property int rowIndex
                first: rowIndex === 0
                last: rowIndex === root.controls.length - 1
                text: root.controlTitle(control)
                subtext: root.controlSubtext(control)
                icon: control && control.icon ? control.icon : ""
                checked: control ? PluginSettings.value(root.pluginId, control.key) : false
                onToggled: {
                    if (control)
                        PluginSettings.setValue(root.pluginId, control.key, checked);
                }
            }
        }

        Component {
            id: selectRow

            PreferenceSelect {
                property var control
                property int rowIndex
                first: rowIndex === 0
                last: rowIndex === root.controls.length - 1
                label: root.controlTitle(control)
                subtext: root.controlSubtext(control)
                icon: control && control.icon ? control.icon : ""
                model: control ? control.options : []
                currentValue: control ? PluginSettings.value(root.pluginId, control.key) : ""
                onSelected: next => {
                    if (control)
                        PluginSettings.setValue(root.pluginId, control.key, next);
                }
            }
        }

        Component {
            id: sliderRow

            PreferenceSlider {
                property var control
                property int rowIndex
                first: rowIndex === 0
                last: rowIndex === root.controls.length - 1
                icon: control && control.icon ? control.icon : ""
                label: root.controlTitle(control)
                from: control ? control.min : 0
                to: control ? control.max : 1
                stepSize: control ? control.step : 0
                value: control ? PluginSettings.value(root.pluginId, control.key) : 0
                valueLabel: Number(value).toLocaleString(Qt.locale(), "f", 0)
                onCommitted: next => {
                    if (control)
                        PluginSettings.setValue(root.pluginId, control.key, next);
                }
            }
        }

        Component {
            id: spinRow

            PreferenceStepper {
                property var control
                property int rowIndex
                first: rowIndex === 0
                last: rowIndex === root.controls.length - 1
                label: root.controlTitle(control)
                subtext: root.controlSubtext(control)
                from: control ? control.min : 0
                to: control ? control.max : 1
                stepSize: control ? control.step : 1
                value: control ? PluginSettings.value(root.pluginId, control.key) : 0
                onValueChanged: {
                    if (control)
                        PluginSettings.setValue(root.pluginId, control.key, value);
                }
            }
        }

        Component {
            id: textRow

            PreferenceInput {
                property var control
                property int rowIndex
                first: rowIndex === 0
                last: rowIndex === root.controls.length - 1
                label: root.controlTitle(control)
                subtext: root.controlSubtext(control)
                value: control ? PluginSettings.value(root.pluginId, control.key) : ""
                onEditingFinished: next => {
                    if (control)
                        PluginSettings.setValue(root.pluginId, control.key, next);
                }
            }
        }
    }
}
