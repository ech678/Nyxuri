pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.services.input
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.containers
import qs.ui.effects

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

    M3.StateLayer {
        id: cardStateLayer
        anchors.fill: parent
        radius: M3Tokens.shape.large
        showFocusRing: false
        hovered: itemMouse.containsMouse
        pressed: itemMouse.pressed
        color: root.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        anchors.rightMargin: actionsRow.visible ? actionsRow.width + M3Tokens.padding.small : 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: mouse => {
            if (mouse.button === Qt.LeftButton)
                cardStateLayer.startRipple(mouse.x, mouse.y);
        }
        onReleased: cardStateLayer.finishRipple()
        onCanceled: cardStateLayer.clearRipple()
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
        anchors.leftMargin: M3Tokens.padding.medium
        anchors.rightMargin: M3Tokens.padding.medium
        spacing: M3Tokens.spacing.medium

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
                radius: M3Tokens.shape.medium
                color: M3Tokens.color.m3surfaceContainerHigh
                border.width: 1
                border.color: M3Tokens.color.m3outlineVariant

                Item {
                    id: thumbMaskBox
                    anchors.fill: parent
                    anchors.margins: 1
                    layer.enabled: thumbFrame.visible
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: thumbMaskBox.width
                            height: thumbMaskBox.height
                            radius: Math.max(0, M3Tokens.shape.medium - 1)
                        }
                    }

                    Image {
                        id: thumbImg
                        anchors.fill: parent
                        source: root.isImage && root.previewUrl !== "" ? root.previewUrl : ""
                        asynchronous: true
                        cache: false
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 104
                        sourceSize.height: 104
                    }
                }

                M3.LoadingIndicator {
                    anchors.centerIn: parent
                    visible: root.isImage && thumbImg.status !== Image.Ready
                    running: visible
                    contained: false
                    size: M3Tokens.dp(26)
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
                    color: root.isPin ? M3Tokens.color.m3tertiaryContainer : (root.selected ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainerHigh)
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.iconSymbol
                    iconSize: M3Tokens.size.iconS
                    fill: root.selected || root.isPin ? 1 : 0
                    color: root.isPin ? M3Tokens.color.m3onTertiaryContainer : (root.selected ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3onSurfaceVariant)
                }
            }

            // Alt+1..9 quick index overlay
            Rectangle {
                anchors.fill: parent
                radius: M3Tokens.shape.medium
                visible: root.altHeld && root.quickIndex >= 1 && root.quickIndex <= 9
                color: M3Tokens.color.m3primary

                M3.Label {
                    anchors.centerIn: parent
                    text: String(root.quickIndex)
                    textFormat: Text.PlainText
                    fontKind: "mono"
                    role: "labelLarge"
                    color: M3Tokens.color.m3onPrimary
                }
            }
        }

        // Title + Subtitle
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: M3Tokens.dp(2)

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.extraSmall

                M3.Label {
                    Layout.fillWidth: true
                    text: root.titleText
                    textFormat: Text.PlainText
                    fontKind: (root.isColor || root.isCode) ? "mono" : "ui"
                    role: "bodyMedium"
                    emphasized: root.selected
                    color: root.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                MaterialSymbol {
                    visible: root.isPinned
                    text: "keep"
                    iconSize: M3Tokens.size.iconS
                    fill: 1
                    color: root.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3tertiary
                }
            }

            M3.Label {
                Layout.fillWidth: true
                text: root.subtitleText
                textFormat: Text.PlainText
                role: "bodySmall"
                color: root.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurfaceVariant
                opacity: root.selected ? 0.85 : 1.0
                elide: Text.ElideMiddle
                maximumLineCount: 1
            }
        }

        // Trailing inline actions & feedback
        Row {
            id: actionsRow
            Layout.alignment: Qt.AlignVCenter
            spacing: M3Tokens.spacing.extraSmall
            visible: root.selected || itemMouse.containsMouse || root.actionForThis

            M3.Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.actionForThis && (root.actionState === "copied" || root.actionState === "pasted" || root.actionState === "error")
                text: root.actionState === "pasted" ? I18n.tr("Pasted") : (root.actionState === "copied" ? I18n.tr("Copied") : I18n.tr("Failed"))
                textFormat: Text.PlainText
                role: "labelMedium"
                color: root.actionState === "error" ? M3Tokens.color.m3error : M3Tokens.color.m3primary
            }

            M3.IconButton {
                id: pinBtn
                visible: (!root.actionForThis || root.actionState === "idle") && !root.isImage && root.kind !== "binary"
                size: "xs"
                widthVariant: "narrow"
                variant: "standard"
                expandTouchTarget: false
                toggleable: true
                autoToggle: false
                checked: root.isPinned
                icon: "keep"
                accessibleName: root.isPinned ? I18n.tr("Unpin (Ctrl+P)") : I18n.tr("Pin (Ctrl+P)")
                onClicked: root.pinClicked()

                PopupToolTip {
                    extraVisibleCondition: pinBtn.hovered
                    text: pinBtn.accessibleName
                }
            }

            M3.IconButton {
                id: pasteBtn
                visible: (!root.actionForThis || root.actionState === "idle") && root.canPaste
                size: "xs"
                widthVariant: "narrow"
                variant: "standard"
                expandTouchTarget: false
                icon: "content_paste"
                accessibleName: I18n.tr("Paste (Enter)")
                enabled: !root.actionRunning
                onClicked: root.pasteClicked()

                PopupToolTip {
                    extraVisibleCondition: pasteBtn.hovered
                    text: pasteBtn.accessibleName
                }
            }

            M3.IconButton {
                id: copyBtn
                visible: !root.actionForThis || root.actionState === "idle"
                size: "xs"
                widthVariant: "narrow"
                variant: "standard"
                expandTouchTarget: false
                icon: "content_copy"
                accessibleName: I18n.tr("Copy")
                enabled: !root.actionRunning
                onClicked: root.copyClicked()

                PopupToolTip {
                    extraVisibleCondition: copyBtn.hovered
                    text: copyBtn.accessibleName
                }
            }

            M3.IconButton {
                id: deleteBtn
                visible: !root.actionForThis || root.actionState === "idle"
                size: "xs"
                widthVariant: "narrow"
                variant: "standard"
                expandTouchTarget: false
                icon: "delete"
                accessibleName: root.isPin ? I18n.tr("Unpin (Del)") : I18n.tr("Delete (Del)")
                enabled: !root.actionRunning
                onClicked: root.deleteClicked()

                PopupToolTip {
                    extraVisibleCondition: deleteBtn.hovered
                    text: deleteBtn.accessibleName
                }
            }
        }
    }
}
