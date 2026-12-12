pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtQuick.Window
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "../../commons/FileUtils.js" as FileUtils

// Fork & Trim from references/noctalia-legacy-v4/Modules/Panels/Launcher/ClipboardPreview.qml
// Adapted to Nyxuri ClipboardService inspect protocol and L1/L2 NexusStyle tokens.
Rectangle {
    id: root

    required property string entryId
    property bool canRestore: true
    property bool actionRunning: false
    property string actionError: ""
    property bool wrapText: true

    property string requestedId: ""
    property bool waiting: false
    property string failure: ""

    readonly property var detail: {
        const _rev = ClipboardService.detailsRevision;
        return ClipboardService.detail(entryId);
    }
    readonly property string kind: detail ? String(detail.payloadKind || "binary") : ""
    readonly property var files: detail && Array.isArray(detail.files) ? detail.files : []
    readonly property var singleFile: files.length === 1 ? files[0] : null
    readonly property string fullText: detail ? String(detail.searchText !== undefined ? detail.searchText : (detail.preview || "")) : ""
    readonly property string colorHex: {
        if (kind !== "text")
            return "";
        const trimmed = fullText.trim();
        return /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(trimmed) ? trimmed : "";
    }
    readonly property string imageUrl: {
        if (waiting || failure !== "" || !detail)
            return "";
        const candidate = kind === "image"
            ? String(detail.previewUrl || "")
            : (singleFile && singleFile.readable && singleFile.local ? String(singleFile.previewUrl || "") : "");
        const mime = kind === "image" ? String(detail.mimeType || "") : (singleFile ? String(singleFile.mimeType || "") : "");
        return ["image/png", "image/jpeg", "image/gif", "image/webp"].indexOf(mime) >= 0 && candidate.indexOf("file:///") === 0 ? candidate : "";
    }

    signal restoreRequested
    signal routedKey(var event)

    radius: NexusStyle.rounding.large
    color: Appearance.m3colors.m3surfaceContainerLow
    border.width: 1
    border.color: Appearance.colors.colOutlineVariant
    clip: true

    function selectEntry(): void {
        selectionDelay.stop();
        if (requestedId !== "")
            ClipboardService.releasePriorityInspect(requestedId);
        requestedId = "";
        failure = "";
        const cached = ClipboardService.detail(entryId);
        waiting = entryId !== "" && (!cached || cached.payloadKind === "file" || cached.payloadKind === "file-list");
        if (waiting)
            selectionDelay.restart();
    }

    onEntryIdChanged: selectEntry()
    Component.onCompleted: selectEntry()
    Component.onDestruction: {
        if (requestedId !== "")
            ClipboardService.releasePriorityInspect(requestedId);
    }

    Timer {
        id: selectionDelay
        interval: 70
        onTriggered: {
            root.requestedId = root.entryId;
            ClipboardService.inspect(root.entryId, true, true);
        }
    }

    Connections {
        target: ClipboardService
        function onInspected(id) {
            if (id !== root.entryId)
                return;
            root.waiting = false;
            root.failure = "";
        }
        function onInspectFailed(id, code, message) {
            if (id !== root.entryId)
                return;
            root.waiting = false;
            root.failure = message;
        }
    }

    function fileStatus(file): string {
        if (!file.local)
            return I18n.tr("Remote location not read");
        if (file.metadataStatus === "missing" || (!file.metadataStatus && !file.exists))
            return I18n.tr("File no longer exists");
        if (file.metadataStatus === "unreadable" || !file.readable)
            return I18n.tr("Unable to read file");
        if (file.metadataStatus === "unavailable")
            return I18n.tr("Metadata unavailable");
        return "";
    }

    function metadataText(): string {
        if (!detail || waiting || failure !== "")
            return "";
        const parts = [];
        if (kind === "text") {
            const chars = typeof detail.characterCount === "number" ? detail.characterCount : fullText.length;
            const words = fullText.trim() === "" ? 0 : fullText.trim().split(/\s+/).length;
            const lines = typeof detail.textLineCount === "number" ? detail.textLineCount : (fullText === "" ? 0 : fullText.split("\n").length);
            parts.push(`${chars} chars`);
            parts.push(`${words} words`);
            parts.push(`${lines} lines`);
            if (typeof detail.byteSize === "number")
                parts.push(FileUtils.humanReadableSize(detail.byteSize));
        } else if (singleFile) {
            parts.push(singleFile.directory ? I18n.tr("Folder") : (singleFile.mimeType || I18n.tr("File")));
            if (singleFile.sizeKnown === true && !singleFile.directory)
                parts.push(FileUtils.humanReadableSize(singleFile.byteSize));
            const status = fileStatus(singleFile);
            if (status !== "")
                parts.push(status);
        } else if (kind === "image" || kind === "binary") {
            const fmt = (detail.mimeType || "image").split("/").pop().toUpperCase();
            parts.push(fmt);
            if (detail.width > 0 && detail.height > 0)
                parts.push(`${detail.width} × ${detail.height}`);
            if (typeof detail.byteSize === "number")
                parts.push(FileUtils.humanReadableSize(detail.byteSize));
        }
        return parts.join(" • ");
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: NexusStyle.padding.medium
        spacing: NexusStyle.spacing.small

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            // Empty / Loading / Error / Binary fallback
            Column {
                anchors.centerIn: parent
                spacing: NexusStyle.spacing.small
                visible: root.entryId === "" || root.waiting || root.failure !== "" || !root.detail
                         || root.kind === "binary"
                         || (root.kind === "image" && root.imageUrl === "")
                         || (root.files.length > 0 && root.imageUrl === "" && root.kind !== "text")

                BusyIndicator {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.waiting
                    running: visible
                    Material.accent: Appearance.colors.colPrimary
                }

                MaterialSymbol {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !root.waiting && root.files.length === 0
                    text: root.failure !== "" ? "error_outline" : root.entryId === "" ? "content_paste" : "preview_off"
                    iconSize: NexusStyle.icon.large
                    color: root.failure !== "" ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant
                }

                // Multi-file list summary
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: NexusStyle.spacing.extraSmall
                    visible: !root.waiting && root.files.length > 0

                    Repeater {
                        model: root.files.slice(0, 8)
                        delegate: Row {
                            required property var modelData
                            spacing: NexusStyle.spacing.small
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.directory ? "folder" : "description"
                                iconSize: NexusStyle.icon.small
                                color: Appearance.colors.colPrimary
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(modelData.name || modelData.uri || "")
                                font.family: Fonts.ui
                                font.pixelSize: NexusStyle.font.bodyMedium
                                color: Appearance.colors.colOnSurface
                            }
                        }
                    }
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(360, root.width - NexusStyle.padding.extraLarge)
                    visible: !root.waiting && root.files.length === 0
                    text: root.entryId === "" ? I18n.tr("Select an entry")
                        : root.failure !== "" ? root.failure
                        : I18n.tr("Preview unavailable")
                    font.family: Fonts.ui
                    font.pixelSize: NexusStyle.font.bodyMedium
                    color: Appearance.colors.colOnSurfaceVariant
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
            }

            // Color swatch hero preview
            Column {
                anchors.centerIn: parent
                spacing: NexusStyle.spacing.medium
                visible: root.colorHex !== "" && !root.waiting && root.failure === ""

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 112
                    height: 112
                    radius: NexusStyle.rounding.extraLarge
                    color: root.colorHex || "transparent"
                    border.width: 2
                    border.color: Appearance.colors.colOutlineVariant
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.colorHex.toUpperCase()
                    font.family: Fonts.mono
                    font.pixelSize: NexusStyle.font.titleMedium
                    font.weight: NexusStyle.font.titleWeight
                    color: Appearance.colors.colOnSurface
                }
            }

            // Image preview
            Image {
                id: previewImage
                anchors.fill: parent
                visible: root.imageUrl !== "" && !root.waiting && root.failure === ""
                source: root.imageUrl
                asynchronous: true
                cache: false
                fillMode: Image.PreserveAspectFit
                smooth: true
            }

            // Text preview
            Flickable {
                id: textScroll
                anchors.fill: parent
                visible: root.kind === "text" && root.colorHex === "" && !root.waiting && root.failure === ""
                clip: true
                contentWidth: root.wrapText ? width : Math.max(width, bodyText.implicitWidth)
                contentHeight: bodyText.implicitHeight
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
                    width: root.wrapText ? Math.max(0, textScroll.width - NexusStyle.padding.medium) : Math.max(textScroll.width, implicitWidth)
                    height: Math.max(textScroll.height, implicitHeight)
                    text: root.fullText
                    textFormat: TextEdit.PlainText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: root.wrapText ? TextEdit.Wrap : TextEdit.NoWrap
                    color: Appearance.colors.colOnSurface
                    selectedTextColor: Appearance.colors.colOnPrimary
                    selectionColor: Appearance.colors.colPrimary
                    renderType: Fonts.renderType
                    font.family: Fonts.mono
                    font.pixelSize: NexusStyle.font.monoMedium
                    font.hintingPreference: Fonts.hintingPreference

                    Keys.priority: Keys.BeforeItem
                    Keys.onPressed: event => {
                        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_C) {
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
            color: Appearance.colors.colOutlineVariant
            visible: root.entryId !== "" && root.detail !== null
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: NexusStyle.spacing.small
            visible: root.entryId !== "" && root.detail !== null

            StyledText {
                Layout.fillWidth: true
                text: root.actionError !== "" ? root.actionError : root.metadataText()
                font.family: Fonts.ui
                font.pixelSize: NexusStyle.font.labelMedium
                color: root.actionError !== "" ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
            }

            IconButton {
                visible: root.kind === "text" && root.colorHex === ""
                iconName: root.wrapText ? "wrap_text" : "notes"
                selected: root.wrapText
                tooltipText: root.wrapText ? I18n.tr("Wrap lines") : I18n.tr("No line wrap")
                onClicked: root.wrapText = !root.wrapText
            }

            ActionButton {
                filled: true
                iconName: "content_copy"
                text: I18n.tr("Copy")
                enabled: root.canRestore && !root.actionRunning && root.detail !== null
                onClicked: root.restoreRequested()
            }
        }
    }
}
