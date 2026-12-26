pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

ColumnLayout {
    id: root

    property bool enableOnInstall: true

    // Manual install state
    property bool installExpanded: false
    property string installSourceUrl: ""
    property string installSubpath: ""
    property string installRef: ""

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    // Manual install section (preserved anchor + context)
    PreferenceHeader {
        Layout.topMargin: M3Tokens.spacing.medium
        text: I18n.tr("Manual install", "PluginsPage")
    }

    PreferenceAction {
        id: installHeaderAction

        first: true
        last: !root.installExpanded
        icon: "add"
        text: I18n.tr("Install plugin from Git URL", "PluginsPage")
        subtext: root.installExpanded ? I18n.tr("Enter repository Git URL or local directory below") : I18n.tr("Clone and register a community plugin")
        trailingIcon: root.installExpanded ? "expand_less" : "expand_more"
        onClicked: root.installExpanded = !root.installExpanded

        SettingsSearchAnchor {
            id: installAnchor
            target: installHeaderAction
            anchorId: "plugins.section.install"
        }
    }

    ConnectedRect {
        id: installFormCard

        visible: root.installExpanded
        Layout.fillWidth: true
        first: false
        last: true
        implicitHeight: installLayout.implicitHeight + M3Tokens.padding.medium * 2

        ColumnLayout {
            id: installLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.padding.small

            PreferenceInput {
                id: urlInputField

                first: true
                last: false
                label: I18n.tr("Source")
                placeholderText: "https://github.com/…#subpath or local path"
                onEditingFinished: value => root.installSourceUrl = value
            }

            PreferenceInput {
                id: subpathInputField

                first: false
                last: false
                label: I18n.tr("Subpath (optional)")
                placeholderText: "e.g. desktopwidgets"
                onEditingFinished: value => root.installSubpath = value
            }

            PreferenceInput {
                id: refInputField

                first: false
                last: true
                label: I18n.tr("Branch / ref (optional)")
                placeholderText: "e.g. main"
                onEditingFinished: value => root.installRef = value
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.padding.small

                Item {
                    Layout.fillWidth: true
                }

                M3.Button {
                    size: "s"
                    variant: "text"
                    text: I18n.tr("Cancel")
                    onClicked: {
                        root.installExpanded = false;
                        urlInputField.clear();
                        subpathInputField.clear();
                        refInputField.clear();
                        root.installSourceUrl = "";
                        root.installSubpath = "";
                        root.installRef = "";
                    }
                }

                M3.Button {
                    size: "s"
                    variant: "filled"
                    icon: "download"
                    text: PluginManagerService.busy && PluginManagerService.activeOp === "install" ? I18n.tr("Installing…") : I18n.tr("Install")
                    enabled: !PluginManagerService.busy && (urlInputField.field.text.trim().length > 0 || root.installSourceUrl.trim().length > 0)
                    onClicked: {
                        const src = (urlInputField.field.text || root.installSourceUrl).trim();
                        const sub = (subpathInputField.field.text || root.installSubpath).trim();
                        const ref = (refInputField.field.text || root.installRef).trim();
                        if (src.length > 0) {
                            PluginManagerService.installPlugin(src, root.enableOnInstall, sub, ref);
                            urlInputField.clear();
                            subpathInputField.clear();
                            refInputField.clear();
                            root.installSourceUrl = "";
                            root.installSubpath = "";
                            root.installRef = "";
                            root.installExpanded = false;
                        }
                    }
                }
            }
        }
    }
}
