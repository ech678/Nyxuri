pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../commons/FileUtils.js" as FileUtils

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

    readonly property color cardSurfaceColor: {
        if (isColor)
            return Qt.color(colorHex);
        if (isPin)
            return Appearance.colors.colTertiaryContainer;
        if (selected)
            return Appearance.colors.colSecondaryContainer;
        return Appearance.m3colors.m3surfaceContainerHigh;
    }

    readonly property color inkPrimary: {
        if (isColor)
            return darkColorBg ? Appearance.colors.colOnImage : Appearance.applyAlpha(Appearance.m3colors.m3scrim, 0.87);
        if (isPin)
            return Appearance.colors.colOnTertiaryContainer;
        if (selected)
            return Appearance.colors.colOnSecondaryContainer;
        return Appearance.colors.colOnSurface;
    }

    readonly property color inkSecondary: {
        if (isColor)
            return darkColorBg ? Appearance.colors.colOnImageMuted : Appearance.applyAlpha(Appearance.m3colors.m3scrim, 0.65);
        if (isPin)
            return Appearance.applyAlpha(Appearance.colors.colOnTertiaryContainer, 0.82);
        if (selected)
            return Appearance.applyAlpha(Appearance.colors.colOnSecondaryContainer, 0.82);
        return Appearance.colors.colOnSurfaceVariant;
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
        NumberAnimation {
            duration: Appearance.animation.expressiveFastSpatial.duration
            easing.type: Appearance.animation.expressiveFastSpatial.type
            easing.bezierCurve: Appearance.animation.expressiveFastSpatial.bezierCurve
        }
    }

    Rectangle {
        id: cardBg
        anchors.fill: parent
        radius: NexusStyle.rounding.largeIncreased
        color: root.cardSurfaceColor
        border.width: root.selected ? 2 : 1
        border.color: root.selected
            ? Appearance.colors.colPrimary
            : (root.isPin ? Appearance.applyAlpha(Appearance.colors.colTertiary, 0.35) : Appearance.colors.colOutlineVariant)
        clip: true
        antialiasing: true

        Behavior on color {
            ColorAnimation {
                duration: Appearance.animation.expressiveFastEffects.duration
                easing.type: Appearance.animation.expressiveFastEffects.type
                easing.bezierCurve: Appearance.animation.expressiveFastEffects.bezierCurve
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Appearance.animation.expressiveFastEffects.duration
                easing.type: Appearance.animation.expressiveFastEffects.type
                easing.bezierCurve: Appearance.animation.expressiveFastEffects.bezierCurve
            }
        }

        StateLayer {
            anchors.fill: parent
            layerRadius: cardBg.radius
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
                        radius: Math.max(0, NexusStyle.rounding.largeIncreased - (root.selected ? 2 : 1))
                    }
                }

                Image {
                    id: thumbImage
                    anchors.fill: parent
                    source: root.isImage ? root.previewUrl : ""
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: Math.max(240, Math.round(root.width))
                    sourceSize.height: Math.max(240, Math.round(root.height))
                    opacity: status === Image.Ready ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Appearance.animation.expressiveDefaultEffects.duration
                            easing.type: Appearance.animation.expressiveDefaultEffects.type
                            easing.bezierCurve: Appearance.animation.expressiveDefaultEffects.bezierCurve
                        }
                    }
                }
            }

            MaterialLoadingIndicator {
                anchors.centerIn: parent
                visible: root.isImage && thumbImage.status !== Image.Ready
                running: visible
                contained: false
                implicitWidth: 36
                implicitHeight: 36
            }

            // Bottom floating image metadata pill
            Rectangle {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: NexusStyle.padding.small
                implicitWidth: imgMetaRow.implicitWidth + NexusStyle.padding.medium
                implicitHeight: 24
                radius: NexusStyle.rounding.full
                color: Appearance.applyAlpha(Appearance.m3colors.m3scrim, 0.65)

                Row {
                    id: imgMetaRow
                    anchors.centerIn: parent
                    spacing: NexusStyle.spacing.extraSmall

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "image"
                        iconSize: NexusStyle.icon.small
                        color: Appearance.colors.colOnImage
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.imageMetaText
                        textFormat: Text.PlainText
                        font.family: Fonts.ui
                        font.pixelSize: NexusStyle.font.labelSmall
                        font.weight: NexusStyle.font.labelMediumWeight
                        color: Appearance.colors.colOnImage
                    }
                }
            }
        }

        // Color swatch card layout
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: NexusStyle.padding.medium
            visible: root.isColor
            spacing: NexusStyle.spacing.extraSmall

            RowLayout {
                Layout.fillWidth: true
                spacing: NexusStyle.spacing.extraSmall

                MaterialSymbol {
                    text: "palette"
                    iconSize: NexusStyle.icon.small
                    color: root.inkSecondary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Color")
                    textFormat: Text.PlainText
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.labelMedium
                    font.weight: NexusStyle.font.labelMediumWeight
                    color: root.inkSecondary
                }
            }

            Item { Layout.fillHeight: true }

            StyledText {
                Layout.fillWidth: true
                text: root.colorHex.toUpperCase()
                textFormat: Text.PlainText
                font.family: Fonts.mono
                font.pixelSize: NexusStyle.font.titleMedium
                font.weight: NexusStyle.font.titleWeight
                color: root.inkPrimary
                elide: Text.ElideRight
            }
        }

        // Text / Link / Code / File sticky-note body
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: NexusStyle.padding.medium
            visible: !root.isImage && !root.isColor
            spacing: NexusStyle.spacing.small

            // Note header row: icon chip + label + pin indicator
            RowLayout {
                Layout.fillWidth: true
                spacing: NexusStyle.spacing.extraSmall

                Rectangle {
                    implicitWidth: 24
                    implicitHeight: 24
                    radius: NexusStyle.rounding.small
                    color: root.isPin
                        ? Appearance.applyAlpha(Appearance.colors.colOnTertiaryContainer, 0.14)
                        : (root.selected ? Appearance.colors.colPrimaryContainer : Appearance.m3colors.m3surfaceContainerHighest)

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: String(root.entry?.icon || "notes")
                        iconSize: NexusStyle.icon.small
                        fill: root.selected || root.isPin ? 1 : 0
                        color: root.isPin
                            ? Appearance.colors.colOnTertiaryContainer
                            : (root.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colPrimary)
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.badgeText
                    textFormat: Text.PlainText
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.labelMedium
                    font.weight: NexusStyle.font.labelMediumWeight
                    color: root.inkSecondary
                    elide: Text.ElideRight
                }

                MaterialSymbol {
                    visible: root.isPinned
                    text: "keep"
                    iconSize: NexusStyle.icon.small
                    fill: 1
                    color: root.isPin ? Appearance.colors.colOnTertiaryContainer : Appearance.colors.colTertiary
                }
            }

            // Note content text
            StyledText {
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
                font.family: root.isCode ? Fonts.mono : Fonts.ui
                font.pixelSize: root.isCode ? NexusStyle.font.monoSmall : NexusStyle.font.bodySmall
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
            anchors.margins: NexusStyle.padding.small
            visible: root.altHeld && root.quickIndex >= 1 && root.quickIndex <= 9
            implicitWidth: 24
            implicitHeight: 24
            radius: NexusStyle.rounding.small
            color: Appearance.colors.colPrimary
            z: 5

            StyledText {
                anchors.centerIn: parent
                text: String(root.quickIndex)
                textFormat: Text.PlainText
                font.family: Fonts.mono
                font.pixelSize: NexusStyle.font.labelMedium
                font.weight: NexusStyle.font.labelLargeWeight
                color: Appearance.colors.colOnPrimary
            }
        }

        // Floating hover/selected action pill (Pin, Copy, Delete)
        Rectangle {
            id: hoverActionsPill
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: NexusStyle.padding.small
            visible: cardMouse.containsMouse || root.selected || root.actionForThis
            implicitWidth: hoverActionsRow.implicitWidth + NexusStyle.padding.small
            implicitHeight: 32
            radius: NexusStyle.rounding.full
            color: Appearance.applyAlpha(Appearance.m3colors.m3surfaceContainerHighest, 0.94)
            border.width: 1
            border.color: Appearance.colors.colOutlineVariant
            z: 6

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }

            Row {
                id: hoverActionsRow
                anchors.centerIn: parent
                spacing: 2

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.actionForThis && (root.actionState === "copied" || root.actionState === "pasted" || root.actionState === "error")
                    leftPadding: NexusStyle.padding.extraSmall
                    rightPadding: NexusStyle.padding.extraSmall
                    text: root.actionState === "pasted" ? I18n.tr("Pasted") : (root.actionState === "copied" ? I18n.tr("Copied") : I18n.tr("Failed"))
                    textFormat: Text.PlainText
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.labelSmall
                    font.weight: NexusStyle.font.labelMediumWeight
                    color: root.actionState === "error" ? Appearance.colors.colError : Appearance.colors.colPrimary
                }

                IconButton {
                    visible: (!root.actionForThis || root.actionState === "idle") && !root.isImage && root.kind !== "binary"
                    controlSize: 28
                    iconSize: NexusStyle.icon.small
                    iconName: "keep"
                    selected: root.isPinned
                    tooltipText: root.isPinned ? I18n.tr("Unpin (Ctrl+P)") : I18n.tr("Pin (Ctrl+P)")
                    onClicked: root.pinClicked()
                }

                IconButton {
                    visible: (!root.actionForThis || root.actionState === "idle") && root.canPaste
                    controlSize: 28
                    iconSize: NexusStyle.icon.small
                    iconName: "content_paste"
                    tooltipText: I18n.tr("Paste (Enter)")
                    enabled: !root.actionRunning
                    onClicked: root.pasteClicked()
                }

                IconButton {
                    visible: !root.actionForThis || root.actionState === "idle"
                    controlSize: 28
                    iconSize: NexusStyle.icon.small
                    iconName: "content_copy"
                    tooltipText: I18n.tr("Copy")
                    enabled: !root.actionRunning
                    onClicked: root.copyClicked()
                }

                IconButton {
                    visible: !root.actionForThis || root.actionState === "idle"
                    controlSize: 28
                    iconSize: NexusStyle.icon.small
                    iconName: "delete"
                    tooltipText: root.isPin ? I18n.tr("Unpin (Del)") : I18n.tr("Delete (Del)")
                    enabled: !root.actionRunning
                    onClicked: root.deleteClicked()
                }
            }
        }
    }
}
