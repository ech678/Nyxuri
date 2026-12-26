pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Standalone rounded catalog tile for the 2-column Browse grid.
ConnectedRect {
    id: catalogCard

    required property var modelData
    required property int index
    property int totalCount: 0
    property bool enableOnInstall: true
    property var localizedText: null

    Layout.fillWidth: true
    Layout.fillHeight: true
    first: true
    last: true
    uniformRadius: M3Tokens.shape.largeIncreased
    implicitHeight: catalogCol.implicitHeight + M3Tokens.padding.medium * 2

    readonly property bool isIncompatible: catalogCard.modelData.compatible === false
    readonly property bool isInstalled: catalogCard.modelData.installed === true
    readonly property string installKey: catalogCard.modelData.subpath ? (catalogCard.modelData.url + "#" + catalogCard.modelData.subpath) : catalogCard.modelData.url
    readonly property bool isInstalling: PluginManagerService.busy && PluginManagerService.activeOp === "install" && (PluginManagerService.targetPluginId === catalogCard.installKey || PluginManagerService.targetPluginId === catalogCard.modelData.id)
    readonly property string descriptionText: catalogCard.localizedText ? catalogCard.localizedText(catalogCard.modelData.description) : ""

    ColumnLayout {
        id: catalogCol

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: M3Tokens.padding.large
        anchors.rightMargin: M3Tokens.padding.large
        spacing: M3Tokens.spacing.extraSmall

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: catalogCard.modelData.name || catalogCard.modelData.id
                color: M3Tokens.color.m3onSurface
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleSmall.size)
                font.weight: M3Tokens.type.baseline.titleSmall.weight
                elide: Text.ElideRight
            }

            M3.Button {
                visible: catalogCard.isInstalled
                size: "xs"
                variant: "text"
                icon: "check_circle"
                text: I18n.tr("Installed")
                enabled: false
            }

            M3.Button {
                visible: !catalogCard.isInstalled && !catalogCard.isIncompatible
                size: "xs"
                variant: "filled"
                icon: "download"
                text: catalogCard.isInstalling ? I18n.tr("Installing…") : I18n.tr("Install")
                enabled: !PluginManagerService.busy
                onClicked: PluginManagerService.installPlugin(catalogCard.modelData.url, catalogCard.enableOnInstall, catalogCard.modelData.subpath || "", catalogCard.modelData.ref || "")
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: catalogCard.descriptionText.length > 0
            text: catalogCard.descriptionText
            color: M3Tokens.color.m3onSurfaceVariant
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        StyledText {
            Layout.fillWidth: true
            text: {
                const meta = [catalogCard.modelData.id];
                if (catalogCard.modelData.version)
                    meta.push("v" + catalogCard.modelData.version);
                meta.push(catalogCard.modelData.support === "experimental" ? I18n.tr("Experimental") : I18n.tr("Community"));
                if (catalogCard.modelData.repo_slug)
                    meta.push(catalogCard.modelData.repo_slug);
                return meta.join(" · ");
            }
            color: M3Tokens.color.m3outline
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
            elide: Text.ElideRight
        }

        StyledText {
            Layout.fillWidth: true
            visible: catalogCard.isIncompatible
            text: I18n.tr("Incompatible: %1").arg(catalogCard.modelData.error || "")
            color: M3Tokens.color.m3error
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
            wrapMode: Text.Wrap
        }
    }
}
