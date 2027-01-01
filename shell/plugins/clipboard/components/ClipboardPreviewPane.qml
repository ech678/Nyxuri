pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import QtQuick.Controls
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

// Hero M3 Expressive clipboard preview card (split pane & masonry Space-preview sheet).
Rectangle {
    id: root

    required property string entryId
    property bool canRestore: true
    property bool canPaste: true
    property bool actionRunning: false
    property string actionError: ""
    property bool wrapText: true
    property bool modalSheet: false

    property string requestedId: ""
    property bool waiting: false
    property string failure: ""

    readonly property var baseEntry: {
        const _rev = ClipboardService.revision;
        return ClipboardService.findEntry(entryId);
    }
    readonly property var detail: {
        const _rev = ClipboardService.detailsRevision;
        const _listRev = ClipboardService.revision;
        return ClipboardService.detail(entryId) || baseEntry;
    }
    readonly property bool isPin: !!baseEntry?.isPin
    readonly property bool isPinned: isPin || !!baseEntry?.pinned
    readonly property string kind: detail ? String(detail.payloadKind || "text") : ""
    readonly property string subtype: detail ? String(detail.textSubtype || "plain") : ""
    readonly property var files: detail && Array.isArray(detail.files) ? detail.files : []
    readonly property string fullText: detail ? String(detail.searchText !== undefined ? detail.searchText : (detail.preview || "")) : ""
    readonly property string colorHex: detail ? String(detail.colorHex || "") : ""
    readonly property bool isColor: colorHex !== ""
    readonly property bool isLink: subtype === "link"
    readonly property bool isCode: subtype === "code"
    readonly property bool isImage: kind === "image"
    readonly property string imageUrl: {
        if (waiting || failure !== "" || !detail)
            return "";
        const url = String(detail.previewUrl || "");
        return url.indexOf("file:///") === 0 ? url : "";
    }

    readonly property string colorRgbText: {
        if (!isColor)
            return "";
        const c = Qt.color(colorHex);
        const r = Math.round(c.r * 255);
        const g = Math.round(c.g * 255);
        const b = Math.round(c.b * 255);
        return "rgb(" + r + ", " + g + ", " + b + ")";
    }

    readonly property string colorHslText: {
        if (!isColor)
            return "";
        const c = Qt.color(colorHex);
        const r = c.r;
        const g = c.g;
        const b = c.b;
        const max = Math.max(r, g, b);
        const min = Math.min(r, g, b);
        let h = 0;
        let s = 0;
        const l = (max + min) / 2;
        if (max !== min) {
            const d = max - min;
            s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
            if (max === r)
                h = (g - b) / d + (g < b ? 6 : 0);
            else if (max === g)
                h = (b - r) / d + 2;
            else
                h = (r - g) / d + 4;
            h /= 6;
        }
        return "hsl(" + Math.round(h * 360) + ", " + Math.round(s * 100) + "%, " + Math.round(l * 100) + "%)";
    }

    readonly property string typeLabel: {
        if (isColor)
            return I18n.tr("Color");
        if (isImage)
            return I18n.tr("Image");
        if (isLink)
            return I18n.tr("Link");
        if (isCode)
            return I18n.tr("Code");
        if (kind === "file" || kind === "file-list")
            return I18n.tr("Files");
        if (subtype === "html")
            return "HTML";
        if (kind === "binary")
            return I18n.tr("Binary");
        return I18n.tr("Text");
    }

    readonly property string typeIcon: {
        if (isColor)
            return "palette";
        if (isImage)
            return "image";
        if (isLink)
            return "link";
        if (isCode)
            return "code";
        if (kind === "file" || kind === "file-list")
            return "description";
        if (subtype === "html")
            return "html";
        if (kind === "binary")
            return "data_object";
        return "notes";
    }

    signal restoreRequested(bool plainText)
    signal pasteRequested(bool plainText)
    signal pinRequested
    signal closeRequested
    signal routedKey(var event)
    signal copyTextRequested(string value)

    radius: M3Tokens.shape.largeIncreased
    color: M3Tokens.color.m3surfaceContainerLow
    border.width: 1
    border.color: M3Tokens.color.m3outlineVariant
    clip: true

    function selectEntry(): void {
        selectionDelay.stop();
        inspectTimeoutTimer.stop();
        if (requestedId !== "")
            ClipboardService.releasePriorityInspect(requestedId);
        requestedId = "";
        failure = "";
        if (entryId === "" || entryId.startsWith("pin:")) {
            waiting = false;
            return;
        }
        const cached = ClipboardService.detail(entryId);
        const isImg = baseEntry && baseEntry.payloadKind === "image";
        if (isImg) {
            const hasUrl = !!(cached && cached.previewUrl) || !!(baseEntry && baseEntry.previewUrl);
            waiting = !hasUrl;
            if (waiting) {
                selectionDelay.restart();
                inspectTimeoutTimer.restart();
            }
        } else {
            // Text/files/binary render instantaneously from list preview; inspect full text silently in background.
            waiting = false;
            if (!cached)
                selectionDelay.restart();
        }
    }

    onEntryIdChanged: selectEntry()
    Component.onCompleted: selectEntry()
    Component.onDestruction: {
        inspectTimeoutTimer.stop();
        if (requestedId !== "")
            ClipboardService.releasePriorityInspect(requestedId);
    }

    Timer {
        id: selectionDelay
        interval: 50
        onTriggered: {
            root.requestedId = root.entryId;
            ClipboardService.inspect(root.entryId, true, false);
        }
    }

    Timer {
        id: inspectTimeoutTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (root.waiting)
                root.waiting = false;
        }
    }

    Connections {
        target: ClipboardService
        function onInspected(id) {
            if (id !== root.entryId)
                return;
            inspectTimeoutTimer.stop();
            root.waiting = false;
            root.failure = "";
        }
        function onDetailsRevisionChanged() {
            if (root.isImage && root.imageUrl !== "") {
                inspectTimeoutTimer.stop();
                root.waiting = false;
            }
        }
        function onInspectFailed(id, code, message) {
            if (id !== root.entryId)
                return;
            inspectTimeoutTimer.stop();
            root.waiting = false;
            root.failure = message;
        }
    }

    function metadataText(): string {
        if (!detail || waiting || failure !== "")
            return "";
        const parts = [];
        if (kind === "text") {
            const chars = typeof detail.characterCount === "number" ? detail.characterCount : fullText.length;
            const words = fullText.trim() === "" ? 0 : fullText.trim().split(/\s+/).length;
            const lines = typeof detail.textLineCount === "number" ? detail.textLineCount : (fullText === "" ? 0 : fullText.split("\n").length);
            parts.push(I18n.tr("%1 chars").arg(chars));
            parts.push(I18n.tr("%1 words").arg(words));
            parts.push(I18n.tr("%1 lines").arg(lines));
            if (typeof detail.byteSize === "number")
                parts.push(FileUtils.humanReadableSize(detail.byteSize));
        } else if (kind === "image" || kind === "binary") {
            const fmt = (detail.mimeType || "image").split("/").pop().toUpperCase();
            parts.push(fmt);
            if (detail.width > 0 && detail.height > 0)
                parts.push(`${detail.width} × ${detail.height}`);
            if (typeof detail.byteSize === "number")
                parts.push(FileUtils.humanReadableSize(detail.byteSize));
        } else if (files.length > 0) {
            parts.push(I18n.tr("%n file(s)", "clipboard file count", files.length));
        }
        return parts.join(" · ");
    }

    MouseArea {
        anchors.fill: parent
        visible: root.modalSheet
        enabled: root.modalSheet
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: M3Tokens.padding.large
        spacing: M3Tokens.spacing.medium

        // Top header bar: type badge + pin badge + quick tools
        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small
            visible: root.entryId !== ""

            Rectangle {
                implicitWidth: badgeRow.implicitWidth + M3Tokens.padding.medium
                implicitHeight: M3Tokens.dp(28)
                radius: M3Tokens.shape.full
                color: root.isPin ? M3Tokens.color.m3tertiaryContainer : M3Tokens.color.m3secondaryContainer

                Row {
                    id: badgeRow
                    anchors.centerIn: parent
                    spacing: M3Tokens.spacing.extraSmall

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.typeIcon
                        iconSize: M3Tokens.size.iconS
                        fill: 1
                        color: root.isPin ? M3Tokens.color.m3onTertiaryContainer : M3Tokens.color.m3onSecondaryContainer
                    }

                    M3.Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.typeLabel
                        textFormat: Text.PlainText
                        role: "labelMedium"
                        color: root.isPin ? M3Tokens.color.m3onTertiaryContainer : M3Tokens.color.m3onSecondaryContainer
                    }
                }
            }

            Rectangle {
                visible: root.isPinned
                implicitWidth: pinChipRow.implicitWidth + M3Tokens.padding.medium
                implicitHeight: M3Tokens.dp(28)
                radius: M3Tokens.shape.full
                color: M3Tokens.color.m3tertiaryContainer

                Row {
                    id: pinChipRow
                    anchors.centerIn: parent
                    spacing: M3Tokens.spacing.extraSmall

                    MaterialSymbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "keep"
                        iconSize: M3Tokens.size.iconS
                        fill: 1
                        color: M3Tokens.color.m3onTertiaryContainer
                    }

                    M3.Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.tr("Pinned")
                        textFormat: Text.PlainText
                        role: "labelMedium"
                        color: M3Tokens.color.m3onTertiaryContainer
                    }
                }
            }

            Item {
                Layout.fillWidth: true
            }

            M3.IconButton {
                id: openLinkBtn
                visible: root.isLink && root.fullText.trim() !== ""
                size: "xs"
                variant: "standard"
                icon: "open_in_new"
                accessibleName: I18n.tr("Open link")
                onClicked: Qt.openUrlExternally(root.fullText.trim())

                PopupToolTip {
                    extraVisibleCondition: openLinkBtn.hovered
                    text: openLinkBtn.accessibleName
                }
            }

            M3.IconButton {
                id: wrapToggleBtn
                visible: root.kind === "text" && !root.isColor && !root.isLink
                size: "xs"
                variant: "standard"
                toggleable: true
                autoToggle: false
                checked: root.wrapText
                icon: root.wrapText ? "wrap_text" : "notes"
                accessibleName: root.wrapText ? I18n.tr("Wrap lines") : I18n.tr("No line wrap")
                onClicked: root.wrapText = !root.wrapText

                PopupToolTip {
                    extraVisibleCondition: wrapToggleBtn.hovered
                    text: wrapToggleBtn.accessibleName
                }
            }

            M3.IconButton {
                id: closePreviewBtn
                visible: root.modalSheet
                size: "xs"
                variant: "standard"
                icon: "close"
                accessibleName: I18n.tr("Close preview")
                onClicked: root.closeRequested()

                PopupToolTip {
                    extraVisibleCondition: closePreviewBtn.hovered
                    text: closePreviewBtn.accessibleName
                }
            }
        }

        // Main preview canvas
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            // Empty / Loading / Error / Binary / File list
            Column {
                anchors.centerIn: parent
                spacing: M3Tokens.spacing.small
                visible: root.entryId === "" || root.waiting || root.failure !== "" || !root.detail || root.kind === "binary" || (root.isImage && root.imageUrl === "") || (root.files.length > 0 && root.imageUrl === "")

                M3.LoadingIndicator {
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: M3Tokens.size.iconXL
                    contained: false
                    visible: root.waiting
                    running: visible
                }

                MaterialSymbol {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !root.waiting && root.files.length === 0
                    text: root.failure !== "" ? "error_outline" : root.entryId === "" ? "content_paste" : "preview_off"
                    iconSize: M3Tokens.size.iconL
                    color: root.failure !== "" ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
                }

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: M3Tokens.spacing.small
                    visible: !root.waiting && root.files.length > 0

                    Repeater {
                        model: root.files.slice(0, 10)
                        delegate: Row {
                            required property var modelData
                            spacing: M3Tokens.spacing.small

                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.directory ? "folder" : "description"
                                iconSize: M3Tokens.size.iconS
                                color: M3Tokens.color.m3primary
                            }

                            M3.Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(modelData.path || modelData.name || "")
                                textFormat: Text.PlainText
                                fontKind: "mono"
                                role: "bodySmall"
                                color: M3Tokens.color.m3onSurface
                            }
                        }
                    }
                }

                M3.Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(340, root.width - M3Tokens.padding.extraLarge)
                    visible: !root.waiting && root.files.length === 0
                    text: root.entryId === "" ? I18n.tr("Select an entry") : root.failure !== "" ? root.failure : I18n.tr("Preview unavailable")
                    textFormat: Text.PlainText
                    role: "bodyMedium"
                    color: M3Tokens.color.m3onSurfaceVariant
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
            }

            // Color Hero Preview (M3E Cookie7Sided swatch + clickable HEX / RGB / HSL pills)
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width, 360)
                spacing: M3Tokens.spacing.large
                visible: root.isColor && !root.waiting && root.failure === ""

                MaterialShapeCanvas {
                    Layout.alignment: Qt.AlignHCenter
                    implicitSize: 128
                    shape: MaterialShapeCanvas.Shape.Cookie7Sided
                    color: root.colorHex || "transparent"
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.small

                    Repeater {
                        model: [
                            {
                                label: "HEX",
                                value: root.colorHex.toUpperCase()
                            },
                            {
                                label: "RGB",
                                value: root.colorRgbText
                            },
                            {
                                label: "HSL",
                                value: root.colorHslText
                            }
                        ]

                        delegate: Rectangle {
                            id: fmtCard
                            required property var modelData
                            Layout.fillWidth: true
                            height: M3Tokens.size.controlS
                            radius: M3Tokens.shape.medium
                            color: M3Tokens.color.m3surfaceContainerHigh
                            border.width: 1
                            border.color: M3Tokens.color.m3outlineVariant

                            M3.StateLayer {
                                id: fmtStateLayer
                                anchors.fill: parent
                                radius: fmtCard.radius
                                showFocusRing: false
                                hovered: fmtMouse.containsMouse
                                pressed: fmtMouse.pressed
                                color: M3Tokens.color.m3onSurface
                            }

                            MouseArea {
                                id: fmtMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPressed: mouse => fmtStateLayer.startRipple(mouse.x, mouse.y)
                                onReleased: fmtStateLayer.finishRipple()
                                onCanceled: fmtStateLayer.clearRipple()
                                onClicked: root.copyTextRequested(String(modelData.value || ""))
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: M3Tokens.padding.medium
                                anchors.rightMargin: M3Tokens.padding.medium
                                spacing: M3Tokens.spacing.small

                                M3.Label {
                                    text: modelData.label
                                    textFormat: Text.PlainText
                                    role: "labelMedium"
                                    color: M3Tokens.color.m3primary
                                }

                                M3.Label {
                                    Layout.fillWidth: true
                                    text: modelData.value
                                    textFormat: Text.PlainText
                                    fontKind: "mono"
                                    role: "bodySmall"
                                    color: M3Tokens.color.m3onSurface
                                    elide: Text.ElideRight
                                }

                                MaterialSymbol {
                                    text: "content_copy"
                                    iconSize: M3Tokens.size.iconS
                                    color: M3Tokens.color.m3onSurfaceVariant
                                }
                            }
                        }
                    }
                }
            }

            // Image Hero Preview
            Rectangle {
                id: previewImgFrame
                anchors.fill: parent
                visible: root.isImage && root.imageUrl !== "" && !root.waiting && root.failure === ""
                radius: M3Tokens.shape.large
                color: M3Tokens.color.m3surfaceContainer

                Item {
                    id: previewImgBox
                    anchors.fill: parent
                    anchors.margins: M3Tokens.padding.small
                    layer.enabled: previewImgFrame.visible
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: previewImgBox.width
                            height: previewImgBox.height
                            radius: M3Tokens.innerRadius(M3Tokens.shape.large, M3Tokens.padding.small)
                        }
                    }

                    Image {
                        anchors.fill: parent
                        source: root.imageUrl
                        sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                        asynchronous: true
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }
                }
            }

            // Text / Code / Link Preview
            Flickable {
                id: textScroll
                anchors.fill: parent
                visible: root.kind === "text" && !root.isColor && !root.waiting && root.failure === ""
                clip: true
                readonly property real maskRadius: Math.min(M3Tokens.shape.medium, width / 2, height / 2)
                readonly property real bottomSpacer: M3Tokens.shape.medium + M3Tokens.spacing.medium
                layer.enabled: textScroll.visible && textScroll.maskRadius > 0
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: textScroll.width
                        height: textScroll.height
                        color: "white"
                        antialiasing: true
                        topLeftRadius: 0
                        topRightRadius: 0
                        bottomLeftRadius: textScroll.maskRadius
                        bottomRightRadius: textScroll.maskRadius
                    }
                }
                contentWidth: root.wrapText ? width : Math.max(width, bodyText.implicitWidth)
                contentHeight: bodyText.implicitHeight + textScroll.bottomSpacer
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: StyledScrollBar {}
                WheelScrollController {
                    flickable: textScroll
                }

                Connections {
                    target: root
                    function onEntryIdChanged() {
                        textScroll.contentY = 0;
                    }
                }

                TextEdit {
                    id: bodyText
                    width: root.wrapText ? Math.max(0, textScroll.width - M3Tokens.padding.medium) : Math.max(textScroll.width, implicitWidth)
                    height: Math.max(textScroll.height, implicitHeight)
                    text: root.fullText
                    textFormat: TextEdit.PlainText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: root.wrapText ? TextEdit.Wrap : TextEdit.NoWrap
                    color: M3Tokens.color.m3onSurface
                    selectedTextColor: M3Tokens.color.m3onPrimary
                    selectionColor: M3Tokens.color.m3primary
                    renderType: M3Tokens.font.renderType
                    font.family: (root.isCode || root.isLink) ? M3Tokens.font.mono : M3Tokens.font.ui
                    font.pixelSize: M3Tokens.scaledSize((root.isCode || root.isLink) ? M3Tokens.type.monoSmall : M3Tokens.type.baseline.bodyMedium.size)
                    font.hintingPreference: M3Tokens.font.hintingPreference

                    Keys.priority: Keys.BeforeItem
                    Keys.onPressed: event => {
                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_C && bodyText.selectedText.length > 0) {
                            bodyText.copy();
                            event.accepted = true;
                        } else {
                            root.routedKey(event);
                        }
                    }
                }
            }
        }

        // Divider + Footer bar
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: M3Tokens.color.m3outlineVariant
            visible: root.entryId !== "" && root.detail !== null
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small
            visible: root.entryId !== "" && root.detail !== null

            M3.Label {
                Layout.fillWidth: true
                text: root.actionError !== "" ? root.actionError : root.metadataText()
                role: "labelMedium"
                color: root.actionError !== "" ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
            }

            M3.IconButton {
                id: footerPinBtn
                visible: !root.isImage && root.kind !== "binary"
                size: "s"
                variant: "standard"
                toggleable: true
                autoToggle: false
                checked: root.isPinned
                icon: "keep"
                accessibleName: root.isPinned ? I18n.tr("Unpin (Ctrl+P)") : I18n.tr("Pin (Ctrl+P)")
                onClicked: root.pinRequested()

                PopupToolTip {
                    extraVisibleCondition: footerPinBtn.hovered
                    text: footerPinBtn.accessibleName
                }
            }

            M3.Button {
                visible: root.subtype === "html"
                size: "s"
                variant: "tonal"
                icon: "notes"
                text: I18n.tr("Plain text")
                enabled: root.canRestore && !root.actionRunning && root.detail !== null
                onClicked: root.restoreRequested(true)
            }

            M3.Button {
                size: "s"
                variant: !root.canPaste ? "filled" : "tonal"
                icon: "content_copy"
                text: I18n.tr("Copy")
                enabled: root.canRestore && !root.actionRunning && root.detail !== null
                onClicked: root.restoreRequested(false)
            }

            M3.Button {
                visible: root.canPaste
                size: "s"
                variant: "filled"
                icon: "content_paste"
                text: I18n.tr("Paste")
                enabled: root.canRestore && !root.actionRunning && root.detail !== null
                onClicked: root.pasteRequested(false)
            }
        }
    }
}
