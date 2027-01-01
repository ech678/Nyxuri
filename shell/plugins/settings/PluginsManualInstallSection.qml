pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Collapsible manual Git install form (zero card-in-card nesting).
ColumnLayout {
    id: root

    property bool enableOnInstall: true

    property string installSourceUrl: ""
    property string installSubpath: ""
    property string installRef: ""

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    PreferenceHeader {
        text: I18n.tr("Manual install", "PluginsPage")
    }

    PreferenceCollapsibleGroup {
        id: installGroup

        title: I18n.tr("Install plugin from Git URL", "PluginsPage")
        subtitle: I18n.tr("Clone and register a community plugin")
        icon: "add"
        expanded: false

        SettingsSearchAnchor {
            id: installAnchor
            target: installGroup
            anchorId: "plugins.section.install"
        }

        bodyComponent: Component {
            PreferenceGroup {
                connectTop: false

                PreferenceInput {
                    id: urlInputField

                    label: I18n.tr("Source")
                    placeholderText: "https://github.com/…#subpath or local path"
                    onEditingFinished: value => root.installSourceUrl = value
                }

                PreferenceInput {
                    id: subpathInputField

                    label: I18n.tr("Subpath (optional)")
                    placeholderText: "e.g. desktopwidgets"
                    onEditingFinished: value => root.installSubpath = value
                }

                PreferenceInput {
                    id: refInputField

                    label: I18n.tr("Branch / ref (optional)")
                    placeholderText: "e.g. main"
                    onEditingFinished: value => root.installRef = value
                }

                ConnectedRect {
                    Layout.fillWidth: true
                    implicitHeight: installActions.implicitHeight + M3Tokens.padding.medium * 2

                    RowLayout {
                        id: installActions

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: M3Tokens.padding.largeIncreased
                        anchors.rightMargin: M3Tokens.padding.largeIncreased
                        spacing: M3Tokens.spacing.small

                        Item {
                            Layout.fillWidth: true
                        }

                        M3.Button {
                            size: "s"
                            variant: "text"
                            text: I18n.tr("Cancel")
                            onClicked: {
                                installGroup.expanded = false;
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
                                    installGroup.expanded = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
