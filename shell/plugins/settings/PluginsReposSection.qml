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

    property var formatTimestamp: null

    // Repository management state
    property bool addRepoExpanded: false
    property string editingRepoSlug: ""
    property string confirmingRemoveRepoSlug: ""
    property string repoFormSlug: ""
    property string repoFormUrl: ""
    property string repoFormName: ""
    property string repoFormRef: ""
    property bool repoFormEnabled: true
    readonly property bool hasRepos: (PluginManagerService.repos || []).length > 0
    readonly property bool repoFormVisible: root.addRepoExpanded || root.editingRepoSlug !== ""
    readonly property bool restoreVisible: PluginManagerService.officialRepoAvailable

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    function resetRepoForm() {
        root.repoFormSlug = "";
        root.repoFormUrl = "";
        root.repoFormName = "";
        root.repoFormRef = "";
        root.repoFormEnabled = true;
        repoSlugField.clear();
        repoUrlField.clear();
        repoNameField.clear();
        repoRefField.clear();
    }

    function openEditRepo(repo) {
        root.addRepoExpanded = false;
        root.editingRepoSlug = repo.slug;
        root.repoFormSlug = repo.slug;
        root.repoFormUrl = repo.url || "";
        root.repoFormName = repo.name || "";
        root.repoFormRef = repo.ref || "";
        root.repoFormEnabled = repo.enabled === true;
        repoSlugField.field.text = root.repoFormSlug;
        repoUrlField.field.text = root.repoFormUrl;
        repoNameField.field.text = root.repoFormName;
        repoRefField.field.text = root.repoFormRef;
    }

    PreferenceHeader {
        first: true
        text: I18n.tr("Plugin repositories", "PluginsPage")
    }

    ConnectedRect {
        id: reposIntroCard

        first: true
        last: false
        Layout.fillWidth: true
        implicitHeight: reposIntroRow.implicitHeight + M3Tokens.padding.medium * 2

        RowLayout {
            id: reposIntroRow

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.padding.small

            MaterialSymbol {
                text: "source"
                iconSize: M3Tokens.size.iconM
                color: M3Tokens.color.m3primary
            }

            StyledText {
                Layout.fillWidth: true
                text: I18n.tr("Subscribe to Git collection repos or local plugin directories. Every repository — including the optional community preset — can be disabled, edited, or removed.", "PluginsPage")
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                wrapMode: Text.Wrap
            }
        }

        SettingsSearchAnchor {
            id: reposAnchor
            target: reposIntroCard
            anchorId: "plugins.section.repos"
        }
    }

    // Repository form toggle (Add custom)
    PreferenceAction {
        first: false
        last: !root.repoFormVisible && !root.restoreVisible && !root.hasRepos
        icon: "add"
        text: root.editingRepoSlug !== "" ? I18n.tr("Editing repository: %1").arg(root.editingRepoSlug) : I18n.tr("Add custom repository")
        subtext: I18n.tr("Add a Git URL or read-only local directory of plugins")
        trailingIcon: (root.addRepoExpanded || root.editingRepoSlug !== "") ? "expand_less" : "expand_more"
        onClicked: {
            if (root.editingRepoSlug !== "") {
                root.editingRepoSlug = "";
                root.resetRepoForm();
            } else {
                root.addRepoExpanded = !root.addRepoExpanded;
            }
        }
    }

    // Add / Edit repository form
    ConnectedRect {
        visible: root.repoFormVisible
        Layout.fillWidth: true
        first: false
        last: !root.restoreVisible && !root.hasRepos
        implicitHeight: repoFormLayout.implicitHeight + M3Tokens.padding.medium * 2

        ColumnLayout {
            id: repoFormLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.padding.small

            PreferenceInput {
                id: repoSlugField

                first: true
                last: false
                enabled: root.editingRepoSlug === ""
                label: I18n.tr("Slug")
                placeholderText: "e.g. my-plugins (lowercase, digits, hyphens)"
                onEditingFinished: value => root.repoFormSlug = value
            }

            PreferenceInput {
                id: repoUrlField

                first: false
                last: false
                label: I18n.tr("URL or path")
                placeholderText: "https://github.com/user/repo or /path/to/plugins"
                onEditingFinished: value => root.repoFormUrl = value
            }

            PreferenceInput {
                id: repoNameField

                first: false
                last: false
                label: I18n.tr("Display name (optional)")
                placeholderText: "My Plugins"
                onEditingFinished: value => root.repoFormName = value
            }

            PreferenceInput {
                id: repoRefField

                first: false
                last: true
                label: I18n.tr("Branch / ref (optional)")
                placeholderText: "e.g. main"
                onEditingFinished: value => root.repoFormRef = value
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
                        root.addRepoExpanded = false;
                        root.editingRepoSlug = "";
                        root.resetRepoForm();
                    }
                }

                M3.Button {
                    size: "s"
                    variant: "filled"
                    icon: root.editingRepoSlug !== "" ? "save" : "add"
                    text: root.editingRepoSlug !== "" ? I18n.tr("Save") : I18n.tr("Add")
                    enabled: !PluginManagerService.busy && (root.editingRepoSlug !== "" || (repoSlugField.field.text.trim().length > 0 || root.repoFormSlug.trim().length > 0)) && (repoUrlField.field.text.trim().length > 0 || root.repoFormUrl.trim().length > 0)
                    onClicked: {
                        const slug = (root.editingRepoSlug || repoSlugField.field.text || root.repoFormSlug).trim();
                        const url = (repoUrlField.field.text || root.repoFormUrl).trim();
                        const name = (repoNameField.field.text || root.repoFormName).trim();
                        const ref = (repoRefField.field.text || root.repoFormRef).trim();
                        if (root.editingRepoSlug !== "")
                            PluginManagerService.editRepo(slug, name, url, ref);
                        else
                            PluginManagerService.addRepo(slug, url, name, ref, true);
                        root.addRepoExpanded = false;
                        root.editingRepoSlug = "";
                        root.resetRepoForm();
                    }
                }
            }
        }
    }

    // Restore official preset option (shown only if user removed it)
    PreferenceAction {
        visible: root.restoreVisible
        first: false
        last: !root.hasRepos
        icon: "restore"
        text: I18n.tr("Restore community repository option")
        subtext: "https://github.com/ech678/nyxuri-plugins"
        trailingIcon: "add"
        enabled: !PluginManagerService.busy
        onClicked: PluginManagerService.addRepo("official", "", "", "", false)
    }

    // Repository rows
    Repeater {
        model: PluginManagerService.repos || []

        delegate: PluginRepoRow {
            totalCount: (PluginManagerService.repos || []).length
            confirmingRemoveRepoSlug: root.confirmingRemoveRepoSlug
            formatTimestamp: root.formatTimestamp
            onEditRequested: repo => root.openEditRepo(repo)
            onRemoveRequested: slug => {
                if (root.confirmingRemoveRepoSlug === slug) {
                    root.confirmingRemoveRepoSlug = "";
                    PluginManagerService.removeRepo(slug);
                } else {
                    root.confirmingRemoveRepoSlug = slug;
                }
            }
        }
    }
}
