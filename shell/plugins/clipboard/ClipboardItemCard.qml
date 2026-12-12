pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../commons/FileUtils.js" as FileUtils

// M3 Expressive list row delegate for split details and compact list views.
Item {
    id: root

    required property var entry
    required property int index
    required property bool selected
    property int quickIndex: 0
    property bool altHeld: false
    property bool actionRunning: false
    property bool actionForThis: false
    property string actionState: "idle"
    property bool compactMode: true
    property bool hoverEnabled: true
    property bool canPaste: true

    signal clicked(bool keepOpen)
    signal doubleClicked(bool keepOpen)
    signal hoveredIndex(int idx)
    signal pinClicked
    signal pasteClicked
    signal copyClicked
    signal deleteClicked
    signal contextMenuRequested(real sceneX, real sceneY)

    readonly property string entryId: String(entry?.id || "")
    readonly property bool isPin: !!entry?.isPin
    readonly property bool isPinned: isPin || !!entry?.pinned
    readonly property string kind: String(entry?.payloadKind || "text")
    readonly property string subtype: String(entry?.textSubtype || "plain")
    readonly property string rawPreview: String(entry?.preview || "")
    readonly property string colorHex: String(entry?.colorHex || "")
    readonly property bool isColor: colorHex !== ""
    readonly property bool isLink: subtype === "link"
    readonly property bool isCode: subtype === "code"
    readonly property bool isFile: kind === "file" || kind === "file-list"
    readonly property string previewUrl: {
        const direct = String(entry?.previewUrl || "");
        if (direct !== "")
            return direct;
        const _rev = ClipboardService.detailsRevision;
        const detail = ClipboardService.detail(entryId);
        return detail ? String(detail.previewUrl || "") : "";
    }
    readonly property bool isImage: kind === "image"

    readonly property string titleText: {
        if (isFile) {
            const files = Array.isArray(entry?.files) ? entry.files : [];
            if (files.length > 1)
                return I18n.tr("%n file(s)", "clipboard file count", files.length);
            if (files.length === 1 && String(files[0].name || "") !== "")
                return String(files[0].name);
            return I18n.tr("File");
        }
        if (isImage)
            return I18n.tr("Clipboard image");
        if (kind === "binary")
            return I18n.tr("Binary clipboard content");
        const lines = rawPreview.replace(/\r\n/g, "\n").split("\n").map(l => l.replace(/\t/g, " ").trim()).filter(Boolean);
        if (lines.length > 0)
            return lines[0].slice(0, 180);
        return subtype === "html" ? I18n.tr("HTML content") : I18n.tr("Empty text");
    }

    readonly property string subtitleText: {
        const prefix = root.isPin ? (I18n.tr("Pinned") + " · ") : "";
        if (isColor)
            return prefix + I18n.tr("Color · %1").arg(colorHex.toUpperCase());
        if (isLink) {
            const m = rawPreview.trim().match(/^https?:\/\/([^\/\?#]+)/i);
            return prefix + (m ? m[1] : I18n.tr("Link"));
        }
        if (isFile) {
            const files = Array.isArray(entry?.files) ? entry.files : [];
            if (files.length > 1)
                return prefix + files.slice(0, 3).map(f => String(f.name || "")).filter(Boolean).join(", ");
            if (files.length === 1)
                return prefix + String(files[0].path || I18n.tr("File"));
            return prefix + I18n.tr("File");
        }
        if (isImage) {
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
            return prefix + lines[1].slice(0, 120);
        const bytes = entry?.byteSize ? FileUtils.humanReadableSize(entry.byteSize) : "";
        const typeLabel = isCode ? I18n.tr("Code") : I18n.tr("Text");
        return prefix + [typeLabel, bytes].filter(Boolean).join(" · ");
    }

    readonly property string iconSymbol: {
        if (isLink)
            return "link";
        if (isCode)
            return "code";
        if (isFile)
            return "description";
        if (isImage)
            return "image";
        if (kind === "binary")
            return "data_object";
        return "notes";
    }

    function ensureImageDecoded(): void {
        if (visible && isImage && previewUrl === "" && entryId !== "")
            ClipboardService.inspect(entryId);
    }

    onVisibleChanged: ensureImageDecoded()
    onEntryIdChanged: ensureImageDecoded()
    Component.onCompleted: ensureImageDecoded()

    implicitHeight: root.isImage && root.compactMode ? 72 : 64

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
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPositionChanged: {
            if (root.hoverEnabled)
                root.hoveredIndex(root.index);
        }
        onEntered: {
            if (root.hoverEnabled)
                root.hoveredIndex(root.index);
        }
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                const pt = itemMouse.mapToItem(null, mouse.x, mouse.y);
                root.contextMenuRequested(pt.x, pt.y);
            } else {
                root.clicked((mouse.modifiers & Qt.ControlModifier) !== 0 || (mouse.modifiers & Qt.ShiftModifier) !== 0);
            }
        }
        onDoubleClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                root.doubleClicked((mouse.modifiers & Qt.ControlModifier) !== 0 || (mouse.modifiers & Qt.ShiftModifier) !== 0);
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: NexusStyle.padding.medium
        anchors.rightMargin: NexusStyle.padding.medium
        spacing: NexusStyle.spacing.medium

        // Leading visual: Image thumbnail / Color M3E shape / M3E Shape-wrapped icon
        Item {
            Layout.preferredWidth: root.isImage && root.compactMode ? 52 : 40
            Layout.preferredHeight: root.isImage && root.compactMode ? 52 : 40
            Layout.alignment: Qt.AlignVCenter

            // Image thumbnail
            Rectangle {
                id: thumbFrame
                anchors.fill: parent
                visible: root.isImage
                radius: NexusStyle.rounding.medium
                color: Appearance.m3colors.m3surfaceContainerHigh
                border.width: 1
                border.color: Appearance.colors.colOutlineVariant

                Item {
                    id: thumbMaskBox
                    anchors.fill: parent
                    anchors.margins: 1
                    layer.enabled: thumbFrame.visible
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: thumbMaskBox.width
                            height: thumbMaskBox.height
                            radius: Math.max(0, NexusStyle.rounding.medium - 1)
                        }
                    }

                    Image {
                        id: thumbImg
                        anchors.fill: parent
                        source: root.isImage && root.previewUrl !== "" ? root.previewUrl : ""
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 104
                        sourceSize.height: 104
                    }
                }

                MaterialLoadingIndicator {
                    anchors.centerIn: parent
                    visible: root.isImage && thumbImg.status !== Image.Ready
                    running: visible
                    contained: false
                    implicitWidth: 26
                    implicitHeight: 26
                }
            }

            // Color M3E shape swatch
            MaterialShapeCanvas {
                anchors.centerIn: parent
                visible: root.isColor
                implicitSize: 40
                shape: root.selected ? MaterialShapeCanvas.Shape.Cookie4Sided : MaterialShapeCanvas.Shape.Square
                color: root.colorHex || "transparent"
            }

            // M3E shape badge for text/link/code/file/binary
            Item {
                anchors.fill: parent
                visible: !root.isImage && !root.isColor

                MaterialShapeCanvas {
                    anchors.centerIn: parent
                    implicitSize: 40
                    shape: root.selected ? MaterialShapeCanvas.Shape.Cookie4Sided : MaterialShapeCanvas.Shape.Square
                    color: root.isPin
                        ? Appearance.colors.colTertiaryContainer
                        : (root.selected ? Appearance.colors.colPrimaryContainer : Appearance.m3colors.m3surfaceContainerHigh)
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.iconSymbol
                    iconSize: NexusStyle.icon.small
                    fill: root.selected || root.isPin ? 1 : 0
                    color: root.isPin
                        ? Appearance.colors.colOnTertiaryContainer
                        : (root.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSurfaceVariant)
                }
            }

            // Alt+1..9 quick index overlay
            Rectangle {
                anchors.fill: parent
                radius: NexusStyle.rounding.medium
                visible: root.altHeld && root.quickIndex >= 1 && root.quickIndex <= 9
                color: Appearance.colors.colPrimary

                StyledText {
                    anchors.centerIn: parent
                    text: String(root.quickIndex)
                    textFormat: Text.PlainText
                    font.family: Fonts.mono
                    font.pixelSize: NexusStyle.font.labelLarge
                    font.weight: NexusStyle.font.labelLargeWeight
                    color: Appearance.colors.colOnPrimary
                }
            }
        }

        // Title + Subtitle
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: NexusStyle.spacing.extraSmall

                StyledText {
                    Layout.fillWidth: true
                    text: root.titleText
                    textFormat: Text.PlainText
                    font.family: (root.isColor || root.isCode) ? Fonts.mono : Fonts.ui
                    font.pixelSize: NexusStyle.font.bodyMedium
                    font.weight: root.selected ? Font.Medium : Font.Normal
                    color: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                MaterialSymbol {
                    visible: root.isPinned
                    text: "keep"
                    iconSize: NexusStyle.icon.small
                    fill: 1
                    color: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colTertiary
                }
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
                visible: root.actionForThis && (root.actionState === "copied" || root.actionState === "pasted" || root.actionState === "error")
                text: root.actionState === "pasted" ? I18n.tr("Pasted") : (root.actionState === "copied" ? I18n.tr("Copied") : I18n.tr("Failed"))
                textFormat: Text.PlainText
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.labelMedium
                font.weight: NexusStyle.font.labelMediumWeight
                color: root.actionState === "error" ? Appearance.colors.colError : Appearance.colors.colPrimary
            }

            IconButton {
                visible: (!root.actionForThis || root.actionState === "idle") && !root.isImage && root.kind !== "binary"
                controlSize: 30
                iconSize: NexusStyle.icon.small
                iconName: "keep"
                selected: root.isPinned
                tooltipText: root.isPinned ? I18n.tr("Unpin (Ctrl+P)") : I18n.tr("Pin (Ctrl+P)")
                iconColor: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant
                onClicked: root.pinClicked()
            }

            IconButton {
                visible: (!root.actionForThis || root.actionState === "idle") && root.canPaste
                controlSize: 30
                iconSize: NexusStyle.icon.small
                iconName: "content_paste"
                tooltipText: I18n.tr("Paste (Enter)")
                enabled: !root.actionRunning
                iconColor: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant
                onClicked: root.pasteClicked()
            }

            IconButton {
                visible: !root.actionForThis || root.actionState === "idle"
                controlSize: 30
                iconSize: NexusStyle.icon.small
                iconName: "content_copy"
                tooltipText: I18n.tr("Copy")
                enabled: !root.actionRunning
                iconColor: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant
                onClicked: root.copyClicked()
            }

            IconButton {
                visible: !root.actionForThis || root.actionState === "idle"
                controlSize: 30
                iconSize: NexusStyle.icon.small
                iconName: "delete"
                tooltipText: root.isPin ? I18n.tr("Unpin (Del)") : I18n.tr("Delete (Del)")
                enabled: !root.actionRunning
                iconColor: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant
                onClicked: root.deleteClicked()
            }
        }
    }
}
