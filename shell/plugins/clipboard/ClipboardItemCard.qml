pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../commons/FileUtils.js" as FileUtils

// Fork & Trim from references/iNiR/modules/shared/clipboard/ClipboardItem.qml
// Stripped of multi-theme dialects; styled with Caelestia list aesthetic + M3E icon containers + StateLayer.
Item {
    id: root

    required property var entry
    required property int index
    required property bool selected
    property bool actionRunning: false
    property bool actionForThis: false
    property string actionState: "idle"
    property bool compactMode: true
    property bool hoverEnabled: true

    signal clicked(bool keepOpen)
    signal hoveredIndex(int idx)
    signal copyClicked
    signal deleteClicked

    readonly property string entryId: String(entry?.id || "")
    readonly property string kind: String(entry?.payloadKind || "binary")
    readonly property string rawPreview: String(entry?.preview || "")
    readonly property string trimmedPreview: rawPreview.trim()
    readonly property string colorHex: {
        if (kind !== "text")
            return "";
        return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(trimmedPreview) ? trimmedPreview : "";
    }
    readonly property bool isUrl: kind === "text" && /^https?:\/\/\S+$/i.test(trimmedPreview)
    readonly property string previewUrl: String(entry?.previewUrl || "")
    readonly property bool isImage: kind === "image" && previewUrl.indexOf("file:///") === 0

    readonly property string titleText: {
        if (kind === "file" || kind === "file-list") {
            const files = Array.isArray(entry?.files) ? entry.files : [];
            if (files.length > 1)
                return I18n.tr("%n file(s)", "clipboard file count", files.length);
            if (files.length === 1 && String(files[0].name || "") !== "")
                return String(files[0].name);
            return I18n.tr("File");
        }
        if (kind === "image")
            return I18n.tr("Clipboard image");
        if (kind === "binary")
            return I18n.tr("Binary clipboard content");
        const lines = rawPreview.replace(/\r\n/g, "\n").split("\n").map(l => l.replace(/\t/g, " ").trim()).filter(Boolean);
        if (lines.length > 0)
            return lines[0].slice(0, 180);
        return String(entry?.textSubtype || "") === "html" ? I18n.tr("HTML content") : I18n.tr("Empty text");
    }

    readonly property string subtitleText: {
        if (colorHex !== "")
            return I18n.tr("Color · %1").arg(colorHex.toUpperCase());
        if (isUrl)
            return I18n.tr("Link");
        if (kind === "file" || kind === "file-list") {
            const files = Array.isArray(entry?.files) ? entry.files : [];
            if (files.length > 1)
                return files.slice(0, 3).map(f => String(f.name || "")).filter(Boolean).join(", ");
            if (files.length === 1) {
                const f = files[0];
                const size = f.byteSize ? FileUtils.humanReadableSize(f.byteSize) : "";
                return [f.category || I18n.tr("File"), size].filter(Boolean).join(" · ");
            }
            return I18n.tr("File");
        }
        if (kind === "image") {
            const mime = String(entry?.mimeType || "");
            const fmt = mime.indexOf("/") >= 0 ? mime.split("/").pop().toUpperCase() : "IMG";
            const dims = (entry?.width > 0 && entry?.height > 0) ? `${entry.width}×${entry.height}` : "";
            const size = entry?.byteSize ? FileUtils.humanReadableSize(entry.byteSize) : "";
            return [fmt, dims, size].filter(Boolean).join(" · ");
        }
        if (kind === "binary") {
            const size = entry?.byteSize ? FileUtils.humanReadableSize(entry.byteSize) : "";
            return [I18n.tr("Binary"), size].filter(Boolean).join(" · ");
        }
        const lines = rawPreview.replace(/\r\n/g, "\n").split("\n").map(l => l.replace(/\t/g, " ").trim()).filter(Boolean);
        if (lines.length > 1)
            return lines[1].slice(0, 120);
        const bytes = entry?.byteSize ? FileUtils.humanReadableSize(entry.byteSize) : "";
        return [I18n.tr("Text"), bytes].filter(Boolean).join(" · ");
    }

    readonly property string iconSymbol: {
        if (isUrl)
            return "link";
        if (kind === "file" || kind === "file-list")
            return "description";
        if (kind === "image")
            return "image";
        if (kind === "binary")
            return "data_object";
        return "notes";
    }

    implicitHeight: root.isImage && root.compactMode ? 72 : 60

    StateLayer {
        anchors.fill: parent
        layerRadius: NexusStyle.rounding.large
        hovered: itemMouse.containsMouse
        pressed: itemMouse.pressed
        color: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        anchors.rightMargin: actionsRow.visible ? actionsRow.width + NexusStyle.padding.small : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton
        onPositionChanged: {
            if (root.hoverEnabled)
                root.hoveredIndex(root.index);
        }
        onEntered: {
            if (root.hoverEnabled)
                root.hoveredIndex(root.index);
        }
        onClicked: mouse => root.clicked((mouse.modifiers & Qt.ControlModifier) !== 0 || (mouse.modifiers & Qt.ShiftModifier) !== 0)
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: NexusStyle.padding.medium
        anchors.rightMargin: NexusStyle.padding.medium
        spacing: NexusStyle.spacing.medium

        // Leading visual: Image thumbnail / Color swatch / M3E Shape-wrapped icon
        Item {
            Layout.preferredWidth: root.isImage && root.compactMode ? 52 : 38
            Layout.preferredHeight: root.isImage && root.compactMode ? 52 : 38
            Layout.alignment: Qt.AlignVCenter

            // Image thumbnail
            Rectangle {
                anchors.fill: parent
                visible: root.isImage
                radius: NexusStyle.rounding.medium
                color: Appearance.m3colors.m3surfaceContainerHigh
                clip: true

                Image {
                    anchors.fill: parent
                    source: root.isImage ? root.previewUrl : ""
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 104
                    sourceSize.height: 104
                }
            }

            // Color swatch
            Rectangle {
                anchors.fill: parent
                visible: root.colorHex !== ""
                radius: NexusStyle.rounding.medium
                color: root.colorHex || "transparent"
                border.width: 1
                border.color: Appearance.colors.colOutlineVariant
            }

            // M3E shape badge for text/link/file/binary
            Item {
                anchors.fill: parent
                visible: !root.isImage && root.colorHex === ""

                MaterialShapeCanvas {
                    anchors.centerIn: parent
                    implicitSize: 38
                    shape: root.selected ? MaterialShapeCanvas.Shape.Cookie4Sided : MaterialShapeCanvas.Shape.Square
                    color: root.selected ? Appearance.colors.colPrimaryContainer : Appearance.m3colors.m3surfaceContainerHigh
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.iconSymbol
                    iconSize: NexusStyle.icon.small
                    fill: root.selected ? 1 : 0
                    color: root.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSurfaceVariant
                }
            }
        }

        // Title + Subtitle
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            StyledText {
                Layout.fillWidth: true
                text: root.titleText
                textFormat: Text.PlainText
                font.family: root.colorHex !== "" ? Fonts.mono : Fonts.ui
                font.pixelSize: NexusStyle.font.bodyMedium
                font.weight: root.selected ? Font.Medium : Font.Normal
                color: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            StyledText {
                Layout.fillWidth: true
                text: root.subtitleText
                textFormat: Text.PlainText
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.bodySmall
                color: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant
                opacity: root.selected ? 0.85 : 1.0
                elide: Text.ElideMiddle
                maximumLineCount: 1
            }
        }

        // Trailing inline actions & feedback
        Row {
            id: actionsRow
            Layout.alignment: Qt.AlignVCenter
            spacing: NexusStyle.spacing.extraSmall
            visible: root.selected || itemMouse.containsMouse || root.actionForThis

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.actionForThis && (root.actionState === "copied" || root.actionState === "error")
                text: root.actionState === "copied" ? I18n.tr("Copied") : I18n.tr("Failed")
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.labelMedium
                color: root.actionState === "copied" ? Appearance.colors.colPrimary : Appearance.colors.colError
            }

            IconButton {
                visible: !root.actionForThis || root.actionState === "idle"
                controlSize: 32
                iconSize: NexusStyle.icon.small
                iconName: "content_copy"
                tooltipText: I18n.tr("Copy")
                enabled: !root.actionRunning
                iconColor: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant
                onClicked: root.copyClicked()
            }

            IconButton {
                visible: !root.actionForThis || root.actionState === "idle"
                controlSize: 32
                iconSize: NexusStyle.icon.small
                iconName: "delete"
                tooltipText: I18n.tr("Delete")
                enabled: !root.actionRunning
                iconColor: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant
                onClicked: root.deleteClicked()
            }
        }
    }
}
