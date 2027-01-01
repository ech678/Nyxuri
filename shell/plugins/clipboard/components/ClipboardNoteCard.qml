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

// M3 Expressive Bento sticky-note card for staggered masonry clipboard view.
Item {
    id: root

    required property var entry
    required property int cardIndex
    required property bool selected
    property int quickIndex: 0
    property bool altHeld: false
    property bool hoverEnabled: true
    property bool actionRunning: false
    property bool actionForThis: false
    property string actionState: "idle"
    property bool canPaste: true

    signal clicked
    signal doubleClicked
    signal hoveredIndex(int idx)
    signal pasteClicked
    signal copyClicked
    signal pinClicked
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
    readonly property bool isImage: kind === "image"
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

    readonly property bool darkColorBg: {
        if (!isColor)
            return true;
        const c = Qt.color(colorHex);
        const lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;
        return lum < 0.55;
    }

    readonly property color onScrimInk: Qt.rgba(1, 1, 1, 0.96)
    readonly property color onScrimInkMuted: Qt.rgba(1, 1, 1, 0.82)

    readonly property color cardSurfaceColor: {
        if (isColor)
            return Qt.color(colorHex);
        if (isPin)
            return M3Tokens.color.m3tertiaryContainer;
        if (selected)
            return M3Tokens.color.m3secondaryContainer;
        return M3Tokens.color.m3surfaceContainerHigh;
    }

    readonly property color inkPrimary: {
        if (isColor)
            return darkColorBg ? root.onScrimInk : Qt.alpha(M3Tokens.color.m3scrim, 0.87);
        if (isPin)
            return M3Tokens.color.m3onTertiaryContainer;
        if (selected)
            return M3Tokens.color.m3onSecondaryContainer;
        return M3Tokens.color.m3onSurface;
    }

    readonly property color inkSecondary: {
        if (isColor)
            return darkColorBg ? root.onScrimInkMuted : Qt.alpha(M3Tokens.color.m3scrim, 0.65);
        if (isPin)
            return Qt.alpha(M3Tokens.color.m3onTertiaryContainer, 0.82);
        if (selected)
            return Qt.alpha(M3Tokens.color.m3onSecondaryContainer, 0.82);
        return M3Tokens.color.m3onSurfaceVariant;
    }

    readonly property string badgeText: {
        if (isFile) {
            const count = Number(entry?.fileCount || 0);
            return count > 1 ? I18n.tr("%n file(s)", "clipboard file count", count) : I18n.tr("File");
        }
        if (isLink) {
            const m = rawPreview.trim().match(/^https?:\/\/([^\/\?#]+)/i);
            return m ? m[1] : I18n.tr("Link");
        }
        if (isCode) {
            const lines = Number(entry?.lineCount || 0);
            return lines > 1 ? I18n.tr("Code · %1L").arg(lines) : I18n.tr("Code");
        }
        if (subtype === "html")
            return "HTML";
        if (kind === "binary")
            return I18n.tr("Binary");
        const bytes = Number(entry?.byteSize || 0);
        return bytes > 0 ? FileUtils.humanReadableSize(bytes) : I18n.tr("Text");
    }

    readonly property string imageMetaText: {
        const mime = String(entry?.mimeType || "");
        const fmt = mime.indexOf("/") >= 0 ? mime.split("/").pop().toUpperCase() : "IMG";
        const dims = (entry?.width > 0 && entry?.height > 0) ? (entry.width + "×" + entry.height) : "";
        return [fmt, dims].filter(Boolean).join(" · ");
    }

    function ensureImageDecoded(): void {
        if (visible && isImage && previewUrl === "" && entryId !== "")
            ClipboardService.inspect(entryId);
    }

    onVisibleChanged: ensureImageDecoded()
    onEntryIdChanged: ensureImageDecoded()
    Component.onCompleted: ensureImageDecoded()

    scale: selected ? 1.015 : (cardMouse.pressed ? 0.985 : 1.0)
    z: selected ? 3 : (cardMouse.containsMouse ? 2 : 1)

    Behavior on scale {
        M3.SpatialAnim {
            speed: M3Motion.fast
        }
    }

    Rectangle {
        id: cardBg
        anchors.fill: parent
        radius: M3Tokens.shape.largeIncreased
        color: root.cardSurfaceColor
        border.width: root.selected ? 2 : 1
        border.color: root.selected ? M3Tokens.color.m3primary : (root.isPin ? Qt.alpha(M3Tokens.color.m3tertiary, 0.35) : M3Tokens.color.m3outlineVariant)
        clip: true
        antialiasing: true

        Behavior on color {
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }

        Behavior on border.color {
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }

        M3.StateLayer {
            id: cardStateLayer
            anchors.fill: parent
            radius: cardBg.radius
            showFocusRing: false
            hovered: cardMouse.containsMouse
            pressed: cardMouse.pressed
            color: root.inkPrimary
        }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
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
                    root.hoveredIndex(root.cardIndex);
            }
            onEntered: {
                if (root.hoverEnabled)
                    root.hoveredIndex(root.cardIndex);
            }
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    const pt = cardMouse.mapToItem(null, mouse.x, mouse.y);
                    root.contextMenuRequested(pt.x, pt.y);
                } else {
                    root.clicked();
                }
            }
            onDoubleClicked: mouse => {
                if (mouse.button === Qt.LeftButton)
                    root.doubleClicked();
            }
        }

        // Image content layout (OpacityMask clips image cleanly to card radius)
        Item {
            id: imageContainer
            anchors.fill: parent
            anchors.margins: root.selected ? 2 : 1
            visible: root.isImage

            Item {
                id: imageMaskBox
                anchors.fill: parent
                layer.enabled: imageContainer.visible
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: imageMaskBox.width
                        height: imageMaskBox.height
                        radius: Math.max(0, M3Tokens.shape.largeIncreased - (root.selected ? 2 : 1))
                    }
                }

                Image {
                    id: thumbImage
                    anchors.fill: parent
                    source: root.isImage ? root.previewUrl : ""
                    asynchronous: true
                    cache: false
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: Math.max(240, Math.round(root.width))
                    sourceSize.height: Math.max(240, Math.round(root.height))
                    opacity: status === Image.Ready ? 1 : 0

                    Behavior on opacity {
                        M3.EffectsAnim {
                            speed: M3Motion.normal
                        }
                    }
                }
            }

            M3.LoadingIndicator {
                anchors.centerIn: parent
                visible: root.isImage && thumbImage.status !== Image.Ready
                running: visible
                contained: false
                size: M3Tokens.dp(36)
            }

            // Bottom floating image metadata pill
            Rectangle {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: M3Tokens.padding.small
                implicitWidth: imgMetaRow.implicitWidth + M3Tokens.padding.medium
                implicitHeight: M3Tokens.dp(24)
                radius: M3Tokens.shape.full
                color: Qt.alpha(M3Tokens.color.m3scrim, 0.65)

                Row {
                    id: imgMetaRow
                    anchors.centerIn: parent
                    spacing: M3Tokens.spacing.extraSmall

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "image"
                        iconSize: M3Tokens.size.iconS
                        color: root.onScrimInk
                    }

                    M3.Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.imageMetaText
                        textFormat: Text.PlainText
                        role: "labelSmall"
                        color: root.onScrimInk
                    }
                }
            }
        }

        // Color swatch card layout
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: M3Tokens.padding.medium
            visible: root.isColor
            spacing: M3Tokens.spacing.extraSmall

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.extraSmall

                MaterialSymbol {
                    text: "palette"
                    iconSize: M3Tokens.size.iconS
                    color: root.inkSecondary
                }

                M3.Label {
                    Layout.fillWidth: true
                    text: I18n.tr("Color")
                    textFormat: Text.PlainText
                    role: "labelMedium"
                    color: root.inkSecondary
                }
            }

            Item {
                Layout.fillHeight: true
            }

            M3.Label {
                Layout.fillWidth: true
                text: root.colorHex.toUpperCase()
                textFormat: Text.PlainText
                fontKind: "mono"
                role: "titleMedium"
                color: root.inkPrimary
                elide: Text.ElideRight
            }
        }

        // Text / Link / Code / File sticky-note body
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: M3Tokens.padding.medium
            visible: !root.isImage && !root.isColor
            spacing: M3Tokens.spacing.small

            // Note header row: icon chip + label + pin indicator
            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.extraSmall

                Rectangle {
                    implicitWidth: M3Tokens.dp(24)
                    implicitHeight: M3Tokens.dp(24)
                    radius: M3Tokens.shape.small
                    color: root.isPin ? Qt.alpha(M3Tokens.color.m3onTertiaryContainer, 0.14) : (root.selected ? M3Tokens.color.m3primaryContainer : M3Tokens.color.m3surfaceContainerHighest)

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: String(root.entry?.icon || "notes")
                        iconSize: M3Tokens.size.iconS
                        fill: root.selected || root.isPin ? 1 : 0
                        color: root.isPin ? M3Tokens.color.m3onTertiaryContainer : (root.selected ? M3Tokens.color.m3onPrimaryContainer : M3Tokens.color.m3primary)
                    }
                }

                M3.Label {
                    Layout.fillWidth: true
                    text: root.badgeText
                    textFormat: Text.PlainText
                    role: "labelMedium"
                    color: root.inkSecondary
                    elide: Text.ElideRight
                }

                MaterialSymbol {
                    visible: root.isPinned
                    text: "keep"
                    iconSize: M3Tokens.size.iconS
                    fill: 1
                    color: root.isPin ? M3Tokens.color.m3onTertiaryContainer : M3Tokens.color.m3tertiary
                }
            }

            // Note content text
            M3.Label {
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: {
                    if (root.isFile) {
                        const files = Array.isArray(root.entry?.files) ? root.entry.files : [];
                        return files.map(f => String(f.name || f.path || "")).join("\n");
                    }
                    return root.rawPreview.trim();
                }
                textFormat: Text.PlainText
                fontKind: root.isCode ? "mono" : "ui"
                role: "bodySmall"
                lineHeight: 1.32
                color: root.inkPrimary
                wrapMode: Text.WrapAnywhere
                elide: Text.ElideRight
                verticalAlignment: Text.AlignTop
            }
        }

        // Quick-select Alt+1..9 keycap badge
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: M3Tokens.padding.small
            visible: root.altHeld && root.quickIndex >= 1 && root.quickIndex <= 9
            implicitWidth: M3Tokens.dp(24)
            implicitHeight: M3Tokens.dp(24)
            radius: M3Tokens.shape.small
            color: M3Tokens.color.m3primary
            z: 5

            M3.Label {
                anchors.centerIn: parent
                text: String(root.quickIndex)
                textFormat: Text.PlainText
                fontKind: "mono"
                role: "labelMedium"
                emphasized: true
                color: M3Tokens.color.m3onPrimary
            }
        }

        // Floating hover/selected action pill (Pin, Copy, Delete)
        Rectangle {
            id: hoverActionsPill
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: M3Tokens.padding.small
            visible: cardMouse.containsMouse || root.selected || root.actionForThis
            implicitWidth: hoverActionsRow.implicitWidth + M3Tokens.padding.small
            implicitHeight: M3Tokens.size.controlXS
            radius: M3Tokens.shape.full
            color: Qt.alpha(M3Tokens.color.m3surfaceContainerHighest, 0.94)
            border.width: 1
            border.color: M3Tokens.color.m3outlineVariant
            z: 6

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            Row {
                id: hoverActionsRow
                anchors.centerIn: parent
                spacing: M3Tokens.dp(2)

                M3.Label {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.actionForThis && (root.actionState === "copied" || root.actionState === "pasted" || root.actionState === "error")
                    leftPadding: M3Tokens.padding.extraSmall
                    rightPadding: M3Tokens.padding.extraSmall
                    text: root.actionState === "pasted" ? I18n.tr("Pasted") : (root.actionState === "copied" ? I18n.tr("Copied") : I18n.tr("Failed"))
                    textFormat: Text.PlainText
                    role: "labelSmall"
                    color: root.actionState === "error" ? M3Tokens.color.m3error : M3Tokens.color.m3primary
                }

                M3.IconButton {
                    id: notePinBtn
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
                        extraVisibleCondition: notePinBtn.hovered
                        text: notePinBtn.accessibleName
                    }
                }

                M3.IconButton {
                    id: notePasteBtn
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
                        extraVisibleCondition: notePasteBtn.hovered
                        text: notePasteBtn.accessibleName
                    }
                }

                M3.IconButton {
                    id: noteCopyBtn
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
                        extraVisibleCondition: noteCopyBtn.hovered
                        text: noteCopyBtn.accessibleName
                    }
                }

                M3.IconButton {
                    id: noteDeleteBtn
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
                        extraVisibleCondition: noteDeleteBtn.hovered
                        text: noteDeleteBtn.accessibleName
                    }
                }
            }
        }
    }
}
