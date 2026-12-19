pragma ComponentBehavior: Bound

// Fork & Trim: references/noctalia-legacy-v4/Modules/Panels/Settings/Tabs/ColorScheme/TemplatesSubTab.qml (MIT)
// Adapted to Nyxuri's Nexus M3 design tokens, TemplateService catalog projection,
// per-tile live rendering/error states, and inline custom-template form.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

ColumnLayout {
    id: root

    property var parentModal: null
    property bool addExpanded: false
    property string selectedCategory: ""
    property bool showOnlyActive: false
    property string searchText: ""
    property bool showUnavailable: false

    // Inline custom-template form state (replaces MatugenTemplateAddWindow).
    property string formSourcePath: ""
    property string formId: ""
    property string formOutputPath: ""
    property string formHook: ""
    property bool formAdvanced: false
    property bool _formIdTouched: false

    signal deleteRequested(var templateEntry)

    Layout.fillWidth: true
    spacing: NexusStyle.spacing.medium

    function toggleAddForm() {
        if (root.addExpanded) {
            root.dismissAddForm();
        } else {
            root.openAddForm();
        }
    }

    function openAddForm() {
        root.formSourcePath = "";
        root.formId = "";
        root.formOutputPath = "";
        root.formHook = "";
        root.formAdvanced = false;
        root._formIdTouched = false;
        TemplateService.operationError = "";
        root.addExpanded = true;
    }

    function dismissAddForm() {
        templateFilePicker.dismiss();
        root.addExpanded = false;
    }

    function closeChildWindows() {
        root.dismissAddForm();
    }

    function deriveTemplateId(path) {
        if (!path)
            return "";
        const slash = path.lastIndexOf("/");
        let base = slash >= 0 ? path.substring(slash + 1) : path;
        const dot = base.lastIndexOf(".");
        if (dot > 0)
            base = base.substring(0, dot);
        return base.replace(/[^A-Za-z0-9._-]+/g, "-").replace(/^[.-]+|[.-]+$/g, "").toLowerCase();
    }

    function shortPath(path) {
        const value = String(path || "");
        if (value === "")
            return "";
        const home = Paths.homeDir;
        if (home !== "" && value.indexOf(home + "/") === 0)
            return "~" + value.substring(home.length);
        return value;
    }

    function categoryLabel(category) {
        switch (category) {
        case "":
            return I18n.tr("All");
        case "terminal":
            return I18n.tr("Terminal");
        case "audio":
            return I18n.tr("Audio");
        case "editor":
            return I18n.tr("Editor");
        case "launcher":
            return I18n.tr("Launcher");
        case "system":
            return I18n.tr("System");
        case "compositor":
            return I18n.tr("Compositor");
        case "input":
            return I18n.tr("Input");
        case "browser":
            return I18n.tr("Browser");
        case "user":
            return I18n.tr("User templates");
        default:
            return I18n.tr("Other");
        }
    }

    function isEntryActive(entry) {
        if (!entry || !entry.valid)
            return false;
        for (let i = 0; i < entry.memberIds.length; i += 1) {
            if (!PersonalizationConfig.isMatugenTemplateEnabled(entry.memberIds[i]))
                return false;
        }
        return entry.memberIds.length > 0;
    }

    function isEntryRendering(entry) {
        if (!entry || TemplateService.renderingId === "")
            return false;
        return entry.memberIds.indexOf(TemplateService.renderingId) !== -1;
    }

    function toggleEntry(entry) {
        if (!entry || !entry.valid || !entry.compositorSupported || TemplateService.busy || !PersonalizationConfig.ready)
            return;
        TemplateService.setTemplateEnabled(entry.memberIds, !root.isEntryActive(entry));
    }

    function entryTooltip(entry) {
        if (!entry)
            return "";
        const lines = [];
        if (entry.outputPaths && entry.outputPaths.length > 0) {
            for (let i = 0; i < entry.outputPaths.length; i += 1)
                lines.push(root.shortPath(entry.outputPaths[i]));
        } else if (entry.description) {
            lines.push(entry.description);
        }
        if (!entry.compositorSupported && entry.compositor)
            lines.push(I18n.tr("Compositor: %1").arg(entry.compositor));
        if (entry.renderError) {
            lines.push(entry.renderError);
        } else if (!entry.valid && entry.error) {
            lines.push(entry.error);
        }
        return lines.join("\n");
    }

    function entrySubtitle(entry) {
        if (root.isEntryRendering(entry))
            return I18n.tr("Rendering…");
        if (entry.renderError !== "")
            return I18n.tr("Render failed");
        if (!entry.valid)
            return I18n.tr("Missing file");
        if (!entry.compositorSupported)
            return entry.compositor ? entry.compositor : I18n.tr("Unavailable");
        if (entry.origin === "user")
            return root.shortPath(entry.primaryOutput);
        if (entry.memberIds.length > 1)
            return I18n.tr("%1 files").arg(entry.memberIds.length);
        return root.categoryLabel(entry.category);
    }

    readonly property var allEntries: {
        // Explicit reactive dependencies so QML re-evaluates on registry,
        // render-error, config, or compositor updates.
        const _t = TemplateService.templates;
        const _e = TemplateService.renderErrors;
        const _c = CompositorDriver.sessionCompositor;
        return TemplateService.displayEntries();
    }

    readonly property var availableEntries: root.allEntries.filter(e => e.valid && e.compositorSupported)
    readonly property var unavailableEntries: root.allEntries.filter(e => !e.valid || !e.compositorSupported)

    readonly property var availableCategories: {
        const seen = {};
        const order = ["terminal", "editor", "audio", "launcher", "browser", "system", "compositor", "input", "user", "misc"];
        const out = [];
        for (let i = 0; i < root.availableEntries.length; i += 1) {
            const cat = root.availableEntries[i].category || "misc";
            seen[cat] = true;
        }
        for (let j = 0; j < order.length; j += 1) {
            if (seen[order[j]])
                out.push(order[j]);
        }
        for (const k in seen) {
            if (out.indexOf(k) === -1)
                out.push(k);
        }
        return out;
    }

    readonly property var filteredEntries: {
        const _cfg = PersonalizationConfig.matugenTemplates;
        let result = root.availableEntries;
        const query = root.searchText.toLowerCase().trim();
        if (query !== "") {
            result = result.filter(e =>
                String(e.title || "").toLowerCase().indexOf(query) !== -1
                || String(e.key || "").toLowerCase().indexOf(query) !== -1
                || String(e.description || "").toLowerCase().indexOf(query) !== -1
                || String(e.primaryOutput || "").toLowerCase().indexOf(query) !== -1
            );
        } else {
            if (root.selectedCategory !== "")
                result = result.filter(e => e.category === root.selectedCategory);
            if (root.showOnlyActive)
                result = result.filter(e => root.isEntryActive(e));
        }
        return result;
    }

    readonly property bool formIdError: root.formId !== "" && !/^[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*$/.test(root.formId)
    readonly property bool formOutputError: {
        const trimmed = root.formOutputPath.trim();
        if (trimmed === "")
            return false;
        const validPrefix = trimmed.startsWith("/") || trimmed.startsWith("~/") || trimmed.startsWith("$HOME/");
        return !validPrefix || trimmed.endsWith("/");
    }
    readonly property bool formCanSubmit: !TemplateService.busy && root.formSourcePath !== "" && root.formId.trim() !== "" && !root.formIdError && root.formOutputPath.trim() !== "" && !root.formOutputError

    Connections {
        target: TemplateService
        function onAdded(templateId) {
            if (root.addExpanded)
                root.dismissAddForm();
        }
    }

    // ── Inline expandable custom template form ──────────────────────────────
    ConnectedRect {
        id: addFormCard

        visible: root.addExpanded
        first: true
        last: true
        Layout.fillWidth: true
        implicitHeight: addFormColumn.implicitHeight + NexusStyle.padding.large * 2

        ColumnLayout {
            id: addFormColumn

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: NexusStyle.padding.largeIncreased
            anchors.rightMargin: NexusStyle.padding.largeIncreased
            spacing: NexusStyle.spacing.medium
            enabled: !TemplateService.busy

            RowLayout {
                Layout.fillWidth: true
                spacing: NexusStyle.spacing.small

                MaterialSymbol {
                    text: "note_add"
                    iconSize: NexusStyle.icon.medium
                    color: Appearance.m3colors.m3primary
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Add template")
                        color: Appearance.m3colors.m3onSurface
                        font.pixelSize: NexusStyle.font.bodyLarge
                        font.weight: NexusStyle.font.titleWeight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.formSourcePath !== "" ? root.shortPath(root.formSourcePath) : I18n.tr("Choose a UTF-8 template file using color placeholders")
                        color: Appearance.m3colors.m3onSurfaceVariant
                        font.pixelSize: NexusStyle.font.bodySmall
                        elide: Text.ElideMiddle
                    }
                }

                ActionButton {
                    text: I18n.tr("Choose file")
                    iconName: "folder_open"
                    onClicked: templateFilePicker.openAt(Paths.homeDir)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: NexusStyle.spacing.small

                MaterialFilledTextField {
                    Layout.preferredWidth: Math.min(220, Math.round(addFormColumn.width * 0.36))
                    implicitHeight: 58
                    topPadding: 22
                    bottomPadding: 8
                    labelText: I18n.tr("Template ID")
                    text: root.formId
                    error: root.formIdError
                    onTextEdited: {
                        root._formIdTouched = true;
                        root.formId = text;
                    }
                }

                MaterialFilledTextField {
                    Layout.fillWidth: true
                    implicitHeight: 58
                    topPadding: 22
                    bottomPadding: 8
                    labelText: I18n.tr("Output path")
                    text: root.formOutputPath
                    error: root.formOutputError
                    onTextEdited: root.formOutputPath = text
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.formOutputError
                text: I18n.tr("Use an absolute path, ~/ or $HOME/ (not a directory)")
                color: Appearance.m3colors.m3error
                font.pixelSize: NexusStyle.font.labelSmall
                wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: NexusStyle.spacing.extraSmall

                RippleButton {
                    Layout.preferredWidth: hookToggleRow.implicitWidth + NexusStyle.padding.small * 2
                    Layout.preferredHeight: 32
                    leftPadding: NexusStyle.padding.small
                    rightPadding: NexusStyle.padding.small
                    topPadding: 0
                    bottomPadding: 0
                    buttonRadius: NexusStyle.rounding.small
                    containerColor: "transparent"
                    onClicked: root.formAdvanced = !root.formAdvanced

                    contentItem: RowLayout {
                        id: hookToggleRow
                        spacing: NexusStyle.spacing.extraSmall

                        MaterialSymbol {
                            text: root.formAdvanced ? "expand_less" : "expand_more"
                            iconSize: NexusStyle.icon.small
                            color: Appearance.m3colors.m3onSurfaceVariant
                        }

                        StyledText {
                            text: I18n.tr("Advanced options")
                            color: Appearance.m3colors.m3onSurfaceVariant
                            font.pixelSize: NexusStyle.font.bodySmall
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                }
            }

            MaterialFilledTextField {
                Layout.fillWidth: true
                visible: root.formAdvanced
                implicitHeight: 58
                topPadding: 22
                bottomPadding: 8
                labelText: I18n.tr("Run command after generation")
                text: root.formHook
                onTextEdited: root.formHook = text
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.formAdvanced
                text: I18n.tr("This command runs every time the theme regenerates. Only enable trusted templates.")
                color: Appearance.m3colors.m3onSurfaceVariant
                font.pixelSize: NexusStyle.font.bodySmall
                wrapMode: Text.Wrap
            }

            InlineStatusBanner {
                Layout.fillWidth: true
                visible: TemplateService.operationError !== ""
                tone: "error"
                message: TemplateService.operationError
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: NexusStyle.spacing.small

                Item {
                    Layout.fillWidth: true
                }

                InlineBusyIndicator {
                    Layout.alignment: Qt.AlignVCenter
                    width: implicitWidth
                    height: implicitHeight
                    busy: TemplateService.adding
                }

                ActionButton {
                    text: I18n.tr("Cancel")
                    enabled: !TemplateService.adding
                    onClicked: root.dismissAddForm()
                }

                ActionButton {
                    text: I18n.tr("Add")
                    filled: true
                    enabled: root.formCanSubmit
                    onClicked: TemplateService.add(root.formId.trim(), root.formSourcePath, root.formOutputPath.trim(), root.formHook)
                }
            }
        }
    }

    // ── Search, filter & action toolbar row ─────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: NexusStyle.spacing.small

        NexusSearchBar {
            Layout.fillWidth: true
            placeholderText: I18n.tr("Search templates")
            text: root.searchText
            onTextChanged: root.searchText = text
        }

        InlineBusyIndicator {
            Layout.alignment: Qt.AlignVCenter
            visible: TemplateService.renderingId !== ""
            width: visible ? 18 : 0
            height: visible ? 18 : 0
            busy: TemplateService.renderingId !== ""
        }

        IconButton {
            variant: root.showOnlyActive ? "filled" : "tonal"
            selected: root.showOnlyActive
            iconName: "filter_list"
            tooltipText: root.showOnlyActive ? I18n.tr("Show all") : I18n.tr("Show enabled only")
            onClicked: root.showOnlyActive = !root.showOnlyActive
        }

        IconButton {
            variant: "tonal"
            iconName: "refresh"
            tooltipText: I18n.tr("Refresh templates")
            onClicked: TemplateService.refresh()
        }

        ActionButton {
            filled: !root.addExpanded
            text: root.addExpanded ? I18n.tr("Cancel") : I18n.tr("Add")
            iconName: root.addExpanded ? "close" : "add"
            enabled: !TemplateService.busy && PersonalizationConfig.ready
            onClicked: root.toggleAddForm()
        }
    }

    // ── Category filter chips ───────────────────────────────────────────────
    Flow {
        Layout.fillWidth: true
        spacing: NexusStyle.spacing.extraSmall

        Repeater {
            model: [""].concat(root.availableCategories)

            delegate: RippleButton {
                id: catChip

                required property string modelData
                readonly property bool active: root.searchText.trim() === "" && root.selectedCategory === modelData

                leftPadding: NexusStyle.padding.large
                rightPadding: NexusStyle.padding.large
                topPadding: 0
                bottomPadding: 0
                implicitWidth: Math.max(52, catLabel.implicitWidth + leftPadding + rightPadding)
                implicitHeight: 32
                buttonRadius: NexusStyle.rounding.full
                containerColor: active ? Appearance.m3colors.m3primary : Appearance.m3colors.m3surfaceContainerHigh
                onClicked: {
                    root.searchText = "";
                    root.selectedCategory = catChip.modelData;
                }

                contentItem: StyledText {
                    id: catLabel
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: root.categoryLabel(catChip.modelData)
                    color: catChip.active ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurfaceVariant
                    font.pixelSize: NexusStyle.font.labelMedium
                    font.weight: NexusStyle.font.labelMediumWeight
                }
            }
        }
    }

    // ── Responsive compact tile grid ────────────────────────────────────────
    GridLayout {
        id: templateGrid

        Layout.fillWidth: true
        columns: root.width < 520 ? 2 : 3
        columnSpacing: NexusStyle.spacing.small
        rowSpacing: NexusStyle.spacing.small
        visible: root.filteredEntries.length > 0

        Repeater {
            model: root.filteredEntries

            delegate: Rectangle {
                id: tile

                required property var modelData
                readonly property bool active: {
                    const _cfg = PersonalizationConfig.matugenTemplates;
                    return root.isEntryActive(modelData);
                }
                readonly property bool rendering: root.isEntryRendering(modelData)
                readonly property bool hasError: modelData.renderError !== ""
                readonly property bool isUser: modelData.origin === "user"
                readonly property bool tileHovered: tileMouse.containsMouse || userActionsRow.hovered

                Layout.fillWidth: true
                Layout.preferredHeight: 60
                radius: NexusStyle.rounding.large
                // Strict M3 surface pairing: checked tiles use an elevated clean
                // card with a primary outline and a primary/onPrimary check badge,
                // so extreme palettes (e.g. primary=#000, primaryContainer=#151c26)
                // never collapse into dark bricks with invisible icons.
                color: hasError
                    ? Appearance.m3colors.m3errorContainer
                    : active
                        ? Appearance.m3colors.m3surfaceContainerLowest
                        : Appearance.m3colors.m3surfaceContainer
                border.width: hasError || active ? 1.5 : 1
                border.color: hasError
                    ? Appearance.m3colors.m3error
                    : active
                        ? Appearance.applyAlpha(Appearance.m3colors.m3primary, 0.7)
                        : Appearance.applyAlpha(Appearance.m3colors.m3outlineVariant, 0.45)

                Behavior on color {
                    ColorAnimation {
                        duration: Appearance.animation.expressiveFastEffects.duration
                        easing.type: Appearance.animation.expressiveFastEffects.type
                    }
                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: Appearance.animation.expressiveFastEffects.duration
                        easing.type: Appearance.animation.expressiveFastEffects.type
                    }
                }

                StateLayer {
                    anchors.fill: parent
                    layerRadius: tile.radius
                    color: tile.hasError
                        ? Appearance.m3colors.m3onErrorContainer
                        : Appearance.m3colors.m3onSurface
                    hovered: tile.tileHovered
                    pressed: tileMouse.pressed
                }

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleEntry(tile.modelData)
                }

                // PopupToolTip resolves `popupEdge: "bottom"` to anchor above the tile
                // (Edges.Top) so hovering never covers the card row beneath.
                readonly property string popupEdge: "bottom"

                PopupToolTip {
                    extraVisibleCondition: tileMouse.containsMouse && !userActionsRow.hovered
                    text: root.entryTooltip(tile.modelData)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: NexusStyle.padding.large
                    anchors.rightMargin: NexusStyle.padding.medium
                    spacing: NexusStyle.spacing.small

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignVCenter
                        text: tile.hasError ? "error" : tile.modelData.icon
                        iconSize: NexusStyle.icon.small
                        fill: tile.active || tile.hasError ? 1 : 0
                        color: tile.hasError
                            ? Appearance.m3colors.m3onErrorContainer
                            : tile.active
                                ? Appearance.m3colors.m3onSurface
                                : Appearance.m3colors.m3onSurfaceVariant
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        StyledText {
                            Layout.fillWidth: true
                            text: tile.modelData.title
                            color: tile.hasError
                                ? Appearance.m3colors.m3onErrorContainer
                                : Appearance.m3colors.m3onSurface
                            font.pixelSize: NexusStyle.font.bodyMedium
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: root.entrySubtitle(tile.modelData)
                            color: tile.hasError
                                ? Appearance.applyAlpha(Appearance.m3colors.m3onErrorContainer, 0.85)
                                : Appearance.m3colors.m3onSurfaceVariant
                            font.pixelSize: NexusStyle.font.labelSmall
                            elide: Text.ElideMiddle
                        }
                    }

                    // Trailing state: rendering spinner, retry, user actions, or M3 check badge.
                    InlineBusyIndicator {
                        Layout.alignment: Qt.AlignVCenter
                        visible: tile.rendering
                        width: visible ? 18 : 0
                        height: visible ? 18 : 0
                        busy: tile.rendering
                    }

                    IconButton {
                        visible: tile.hasError && !tile.rendering
                        Layout.alignment: Qt.AlignVCenter
                        controlSize: 28
                        iconSize: 18
                        iconName: "refresh"
                        iconColor: Appearance.m3colors.m3onErrorContainer
                        tooltipText: I18n.tr("Retry")
                        onClicked: TemplateService.retryTemplate(tile.modelData.memberIds)
                    }

                    RowLayout {
                        id: userActionsRow
                        property bool hovered: openBtnHover.hovered || deleteBtnHover.hovered
                        visible: tile.isUser && !tile.rendering && (tile.tileHovered || tile.hasError)
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 0

                        IconButton {
                            controlSize: 26
                            iconSize: 16
                            iconName: "folder_open"
                            tooltipText: I18n.tr("Open template location")
                            onClicked: {
                                if (tile.modelData.members.length > 0)
                                    TemplateService.openLocation(tile.modelData.members[0]);
                            }
                            HoverHandler {
                                id: openBtnHover
                            }
                        }

                        IconButton {
                            controlSize: 26
                            iconSize: 16
                            iconName: "delete"
                            tooltipText: I18n.tr("Delete template")
                            enabled: !TemplateService.busy && PersonalizationConfig.ready
                            onClicked: {
                                if (tile.modelData.members.length > 0)
                                    root.deleteRequested(tile.modelData.members[0]);
                            }
                            HoverHandler {
                                id: deleteBtnHover
                            }
                        }
                    }

                    Rectangle {
                        visible: !tile.rendering && !tile.hasError && !(tile.isUser && tile.tileHovered)
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        Layout.alignment: Qt.AlignVCenter
                        radius: NexusStyle.rounding.full
                        color: tile.active ? Appearance.m3colors.m3primary : "transparent"
                        border.width: tile.active ? 0 : 1.5
                        border.color: Appearance.m3colors.m3outline

                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: tile.active
                            text: "check"
                            iconSize: 14
                            color: Appearance.m3colors.m3onPrimary
                        }
                    }
                }
            }
        }
    }

    // Empty filter state
    ConnectedRect {
        visible: root.filteredEntries.length === 0
        first: true
        last: true
        Layout.fillWidth: true
        implicitHeight: emptyLabel.implicitHeight + NexusStyle.padding.extraLarge * 2

        StyledText {
            id: emptyLabel
            anchors.centerIn: parent
            text: root.searchText.trim() !== "" || root.selectedCategory !== "" || root.showOnlyActive
                ? I18n.tr("No matching templates")
                : I18n.tr("No available templates")
            color: Appearance.m3colors.m3onSurfaceVariant
            font.pixelSize: NexusStyle.font.bodyMedium
        }
    }

    // ── Collapsible unavailable / other-compositor section ──────────────────
    ColumnLayout {
        visible: root.unavailableEntries.length > 0
        Layout.fillWidth: true
        spacing: NexusStyle.padding.extraSmall / 2

        ConnectedRect {
            first: true
            last: !root.showUnavailable
            Layout.fillWidth: true
            implicitHeight: unavailableHeader.implicitHeight + NexusStyle.padding.medium * 2

            StateLayer {
                anchors.fill: parent
                layerRadius: NexusStyle.rounding.extraLarge
                color: Appearance.m3colors.m3onSurface
                hovered: unavailMouse.containsMouse
                pressed: unavailMouse.pressed
            }

            MouseArea {
                id: unavailMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.showUnavailable = !root.showUnavailable
            }

            RowLayout {
                id: unavailableHeader
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: NexusStyle.padding.largeIncreased
                anchors.rightMargin: NexusStyle.padding.largeIncreased
                spacing: NexusStyle.spacing.small

                MaterialSymbol {
                    text: "visibility_off"
                    iconSize: NexusStyle.icon.small
                    color: Appearance.m3colors.m3onSurfaceVariant
                }

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Unavailable or other compositor (%1)").arg(root.unavailableEntries.length)
                    color: Appearance.m3colors.m3onSurfaceVariant
                    font.pixelSize: NexusStyle.font.bodyMedium
                }

                MaterialSymbol {
                    text: root.showUnavailable ? "expand_less" : "expand_more"
                    iconSize: NexusStyle.icon.small
                    color: Appearance.m3colors.m3onSurfaceVariant
                }
            }
        }

        Repeater {
            model: root.showUnavailable ? root.unavailableEntries : []

            delegate: ConnectedRect {
                id: unavailRow
                required property var modelData
                required property int index

                first: false
                last: index === root.unavailableEntries.length - 1
                Layout.fillWidth: true
                implicitHeight: unavailContent.implicitHeight + NexusStyle.padding.medium * 2

                PopupToolTip {
                    extraVisibleCondition: unavailRowHover.hovered
                    text: root.entryTooltip(unavailRow.modelData)
                }

                HoverHandler {
                    id: unavailRowHover
                }

                RowLayout {
                    id: unavailContent
                    opacity: 0.72
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: NexusStyle.padding.largeIncreased
                    anchors.rightMargin: NexusStyle.padding.largeIncreased
                    spacing: NexusStyle.spacing.small

                    MaterialSymbol {
                        text: unavailRow.modelData.valid ? unavailRow.modelData.icon : "error_outline"
                        iconSize: NexusStyle.icon.small
                        color: unavailRow.modelData.valid ? Appearance.m3colors.m3onSurfaceVariant : Appearance.m3colors.m3error
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: unavailRow.modelData.title
                            color: Appearance.m3colors.m3onSurface
                            font.pixelSize: NexusStyle.font.bodyMedium
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: !unavailRow.modelData.valid
                                ? (unavailRow.modelData.error || I18n.tr("Missing file"))
                                : I18n.tr("Only used on %1").arg(unavailRow.modelData.compositor)
                            color: unavailRow.modelData.valid ? Appearance.m3colors.m3onSurfaceVariant : Appearance.m3colors.m3error
                            font.pixelSize: NexusStyle.font.labelSmall
                            elide: Text.ElideRight
                        }
                    }

                    IconButton {
                        visible: unavailRow.modelData.origin === "user"
                        controlSize: 28
                        iconSize: 18
                        iconName: "delete"
                        tooltipText: I18n.tr("Delete template")
                        enabled: !TemplateService.busy && PersonalizationConfig.ready
                        onClicked: {
                            if (unavailRow.modelData.members.length > 0)
                                root.deleteRequested(unavailRow.modelData.members[0]);
                        }
                    }
                }
            }
        }
    }

    FilePickerWindow {
        id: templateFilePicker
        parentModal: root.parentModal
        requiresParentWindow: true
        selectionMode: FilePickerWindow.Files
        nameFilters: ["*"]
        dialogTitle: I18n.tr("Choose template file")
        description: ""
        windowIconName: "description"
        emptyStateText: I18n.tr("No files available")
        selectionPrompt: I18n.tr("Choose template file")
        formatSummary: ""
        onAccepted: (path, isDirectory) => {
            if (!isDirectory) {
                root.formSourcePath = path;
                if (!root._formIdTouched || root.formId.trim() === "")
                    root.formId = root.deriveTemplateId(path);
            }
        }
    }
}
