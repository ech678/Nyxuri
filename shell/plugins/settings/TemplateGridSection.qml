pragma ComponentBehavior: Bound

// Fork & Trim: references/noctalia-legacy-v4/Modules/Panels/Settings/Tabs/ColorScheme/TemplatesSubTab.qml (MIT)
// Adapted to Nyxuri's Nexus M3 design tokens, TemplateService catalog projection,
// per-tile live rendering/error states, and inline custom-template form.

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import "TemplateGridSectionMath.js" as TemplateGridSectionMath
import qs.ui.m3 as M3
import qs.ui.preferences
import "components"

ColumnLayout {
    id: root

    property var parentModal: null
    property bool addExpanded: false
    property string selectedCategory: ""
    property bool showOnlyActive: false
    readonly property alias searchText: templateSearch.text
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
    spacing: M3Tokens.spacing.medium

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
        return TemplateGridSectionMath.deriveTemplateId(path);
    }

    function shortPath(path) {
        return TemplateGridSectionMath.shortPath(path, Paths.homeDir);
    }

    function categoryLabel(category) {
        return TemplateGridSectionMath.categoryLabel(category, text => I18n.tr(text));
    }

    function isEntryActive(entry) {
        return TemplateGridSectionMath.isEntryActive(entry, id => PersonalizationConfig.isMatugenTemplateEnabled(id));
    }

    function isEntryRendering(entry) {
        return TemplateGridSectionMath.isEntryRendering(entry, TemplateService.renderingId);
    }

    function toggleEntry(entry) {
        if (!entry || !entry.valid || !entry.compositorSupported || TemplateService.busy || !PersonalizationConfig.ready)
            return;
        TemplateService.setTemplateEnabled(entry.memberIds, !root.isEntryActive(entry));
    }

    function entryTooltip(entry) {
        return TemplateGridSectionMath.entryTooltip(entry, path => root.shortPath(path), text => I18n.tr(text));
    }

    function entrySubtitle(entry) {
        return TemplateGridSectionMath.entrySubtitle(entry, {
            isRendering: root.isEntryRendering(entry),
            translate: text => I18n.tr(text),
            shortPath: path => root.shortPath(path),
            categoryLabel: category => root.categoryLabel(category)
        });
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
        implicitHeight: addFormColumn.implicitHeight + M3Tokens.padding.large * 2

        ColumnLayout {
            id: addFormColumn

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: M3Tokens.padding.largeIncreased
            anchors.rightMargin: M3Tokens.padding.largeIncreased
            spacing: M3Tokens.spacing.medium
            enabled: !TemplateService.busy

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: "note_add"
                    iconSize: M3Tokens.size.iconM
                    color: M3Tokens.color.m3primary
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.tr("Add template")
                        color: M3Tokens.color.m3onSurface
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.size)
                        font.weight: M3Tokens.type.emphasized.titleLarge.weight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.formSourcePath !== "" ? root.shortPath(root.formSourcePath) : I18n.tr("Choose a UTF-8 template file using color placeholders")
                        color: M3Tokens.color.m3onSurfaceVariant
                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
                        elide: Text.ElideMiddle
                    }
                }

                M3.Button {
                    size: "s"
                    variant: "tonal"
                    icon: "folder_open"
                    text: I18n.tr("Choose file")
                    onClicked: templateFilePicker.openAt(Paths.homeDir)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.small

                M3.TextField {
                    Layout.preferredWidth: Math.min(M3Tokens.dp(220), Math.round(addFormColumn.width * 0.36))
                    variant: "filled"
                    label: I18n.tr("Template ID")
                    text: root.formId
                    error: root.formIdError
                    onTextEdited: editedText => {
                        root._formIdTouched = true;
                        root.formId = editedText;
                    }
                }

                M3.TextField {
                    Layout.fillWidth: true
                    variant: "filled"
                    label: I18n.tr("Output path")
                    text: root.formOutputPath
                    error: root.formOutputError
                    onTextEdited: editedText => root.formOutputPath = editedText
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.formOutputError
                text: I18n.tr("Use an absolute path, ~/ or $HOME/ (not a directory)")
                color: M3Tokens.color.m3error
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: M3Tokens.spacing.extraSmall

                M3.Button {
                    size: "xs"
                    variant: "text"
                    icon: root.formAdvanced ? "expand_less" : "expand_more"
                    text: I18n.tr("Advanced options")
                    onClicked: root.formAdvanced = !root.formAdvanced
                }

                Item {
                    Layout.fillWidth: true
                }
            }

            M3.TextField {
                Layout.fillWidth: true
                visible: root.formAdvanced
                variant: "filled"
                label: I18n.tr("Run command after generation")
                text: root.formHook
                onTextEdited: editedText => root.formHook = editedText
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.formAdvanced
                text: I18n.tr("This command runs every time the theme regenerates. Only enable trusted templates.")
                color: M3Tokens.color.m3onSurfaceVariant
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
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
                spacing: M3Tokens.spacing.small

                Item {
                    Layout.fillWidth: true
                }

                M3.LoadingIndicator {
                    Layout.alignment: Qt.AlignVCenter
                    size: M3Tokens.dp(18)
                    contained: false
                    running: TemplateService.adding
                    visible: TemplateService.adding
                }

                M3.Button {
                    size: "s"
                    variant: "text"
                    text: I18n.tr("Cancel")
                    enabled: !TemplateService.adding
                    onClicked: root.dismissAddForm()
                }

                M3.Button {
                    size: "s"
                    variant: "filled"
                    text: I18n.tr("Add")
                    enabled: root.formCanSubmit
                    onClicked: TemplateService.add(root.formId.trim(), root.formSourcePath, root.formOutputPath.trim(), root.formHook)
                }
            }
        }
    }

    // ── Search, filter & action toolbar row ─────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.small

        NexusSearchBar {
            id: templateSearch
            Layout.fillWidth: true
            placeholderText: I18n.tr("Search templates")
        }

        M3.LoadingIndicator {
            Layout.alignment: Qt.AlignVCenter
            size: M3Tokens.dp(18)
            contained: false
            visible: TemplateService.renderingId !== ""
            running: visible
        }

        M3.IconButton {
            id: filterActiveBtn

            size: "s"
            variant: "tonal"
            toggleable: true
            autoToggle: false
            checked: root.showOnlyActive
            icon: "filter_list"
            accessibleName: root.showOnlyActive ? I18n.tr("Show all") : I18n.tr("Show enabled only")
            onClicked: root.showOnlyActive = !root.showOnlyActive

            PopupToolTip {
                extraVisibleCondition: filterActiveBtn.hovered
                text: filterActiveBtn.accessibleName
            }
        }

        M3.IconButton {
            id: refreshBtn

            size: "s"
            variant: "tonal"
            icon: "refresh"
            accessibleName: I18n.tr("Refresh templates")
            onClicked: TemplateService.refresh()

            PopupToolTip {
                extraVisibleCondition: refreshBtn.hovered
                text: refreshBtn.accessibleName
            }
        }

        M3.Button {
            size: "s"
            variant: root.addExpanded ? "tonal" : "filled"
            text: root.addExpanded ? I18n.tr("Cancel") : I18n.tr("Add")
            icon: root.addExpanded ? "close" : "add"
            enabled: !TemplateService.busy && PersonalizationConfig.ready
            onClicked: root.toggleAddForm()
        }
    }

    // ── Category filter chips ───────────────────────────────────────────────
    Flow {
        Layout.fillWidth: true
        spacing: M3Tokens.spacing.extraSmall

        Repeater {
            model: [""].concat(root.availableCategories)

            delegate: M3.Button {
                id: catChip

                required property string modelData
                readonly property bool active: root.searchText.trim() === "" && root.selectedCategory === modelData

                size: "xs"
                variant: "tonal"
                toggleable: true
                autoToggle: false
                checked: active
                text: root.categoryLabel(catChip.modelData)
                onClicked: {
                    templateSearch.clear();
                    root.selectedCategory = catChip.modelData;
                }
            }
        }
    }

    // ── Responsive compact tile grid ────────────────────────────────────────
    GridLayout {
        id: templateGrid

        Layout.fillWidth: true
        columns: root.width < 520 ? 2 : 3
        columnSpacing: M3Tokens.spacing.small
        rowSpacing: M3Tokens.spacing.small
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
                radius: M3Tokens.shape.large
                // Strict M3 surface pairing: checked tiles use an elevated clean
                // card with a primary outline and a primary/onPrimary check badge,
                // so extreme palettes (e.g. primary=#000, primaryContainer=#151c26)
                // never collapse into dark bricks with invisible icons.
                color: hasError
                    ? M3Tokens.color.m3errorContainer
                    : active
                        ? M3Tokens.color.m3surfaceContainerLowest
                        : M3Tokens.color.m3surfaceContainer
                border.width: hasError || active ? 1.5 : 1
                border.color: hasError
                    ? M3Tokens.color.m3error
                    : active
                        ? Appearance.applyAlpha(M3Tokens.color.m3primary, 0.7)
                        : Appearance.applyAlpha(M3Tokens.color.m3outlineVariant, 0.45)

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
                    id: tileState

                    anchors.fill: parent
                    color: tile.hasError
                        ? M3Tokens.color.m3onErrorContainer
                        : M3Tokens.color.m3onSurface
                    hovered: tile.tileHovered
                    pressed: tileMouse.pressed
                }

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: mouse => tileState.startRipple(mouse.x, mouse.y)
                    onReleased: tileState.finishRipple()
                    onCanceled: tileState.clearRipple()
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
                    anchors.leftMargin: M3Tokens.padding.large
                    anchors.rightMargin: M3Tokens.padding.medium
                    spacing: M3Tokens.spacing.small

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignVCenter
                        text: tile.hasError ? "error" : tile.modelData.icon
                        iconSize: M3Tokens.size.iconS
                        fill: tile.active || tile.hasError ? 1 : 0
                        color: tile.hasError
                            ? M3Tokens.color.m3onErrorContainer
                            : tile.active
                                ? M3Tokens.color.m3onSurface
                                : M3Tokens.color.m3onSurfaceVariant
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: M3Tokens.dp(1)

                        StyledText {
                            Layout.fillWidth: true
                            text: tile.modelData.title
                            color: tile.hasError
                                ? M3Tokens.color.m3onErrorContainer
                                : M3Tokens.color.m3onSurface
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: root.entrySubtitle(tile.modelData)
                            color: tile.hasError
                                ? Appearance.applyAlpha(M3Tokens.color.m3onErrorContainer, 0.85)
                                : M3Tokens.color.m3onSurfaceVariant
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                            elide: Text.ElideMiddle
                        }
                    }

                    // Trailing state: rendering spinner, retry, user actions, or M3 check badge.
                    M3.LoadingIndicator {
                        Layout.alignment: Qt.AlignVCenter
                        size: M3Tokens.dp(18)
                        contained: false
                        visible: tile.rendering
                        running: visible
                    }

                    M3.IconButton {
                        id: retryBtn

                        visible: tile.hasError && !tile.rendering
                        Layout.alignment: Qt.AlignVCenter
                        size: "xs"
                        variant: "standard"
                        tone: "onErrorContainer"
                        icon: "refresh"
                        accessibleName: I18n.tr("Retry")
                        onClicked: TemplateService.retryTemplate(tile.modelData.memberIds)

                        PopupToolTip {
                            extraVisibleCondition: retryBtn.hovered
                            text: retryBtn.accessibleName
                        }
                    }

                    RowLayout {
                        id: userActionsRow
                        property bool hovered: openBtnHover.hovered || deleteBtnHover.hovered
                        visible: tile.isUser && !tile.rendering && (tile.tileHovered || tile.hasError)
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 0

                        M3.IconButton {
                            id: openLocBtn

                            size: "xs"
                            variant: "standard"
                            icon: "folder_open"
                            accessibleName: I18n.tr("Open template location")
                            onClicked: {
                                if (tile.modelData.members.length > 0)
                                    TemplateService.openLocation(tile.modelData.members[0]);
                            }
                            PopupToolTip {
                                extraVisibleCondition: openLocBtn.hovered
                                text: openLocBtn.accessibleName
                            }
                            HoverHandler {
                                id: openBtnHover
                            }
                        }

                        M3.IconButton {
                            id: deleteBtn

                            size: "xs"
                            variant: "standard"
                            icon: "delete"
                            accessibleName: I18n.tr("Delete template")
                            enabled: !TemplateService.busy && PersonalizationConfig.ready
                            onClicked: {
                                if (tile.modelData.members.length > 0)
                                    root.deleteRequested(tile.modelData.members[0]);
                            }
                            PopupToolTip {
                                extraVisibleCondition: deleteBtn.hovered
                                text: deleteBtn.accessibleName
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
                        radius: M3Tokens.shape.full
                        color: tile.active ? M3Tokens.color.m3primary : "transparent"
                        border.width: tile.active ? 0 : 1.5
                        border.color: M3Tokens.color.m3outline

                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: tile.active
                            text: "check"
                            iconSize: 14
                            color: M3Tokens.color.m3onPrimary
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
        implicitHeight: emptyLabel.implicitHeight + M3Tokens.padding.extraLarge * 2

        StyledText {
            id: emptyLabel
            anchors.centerIn: parent
            text: root.searchText.trim() !== "" || root.selectedCategory !== "" || root.showOnlyActive
                ? I18n.tr("No matching templates")
                : I18n.tr("No available templates")
            color: M3Tokens.color.m3onSurfaceVariant
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
        }
    }

    // ── Collapsible unavailable / other-compositor section ──────────────────
    ColumnLayout {
        visible: root.unavailableEntries.length > 0
        Layout.fillWidth: true
        spacing: M3Tokens.dp(2)

        ConnectedRect {
            first: true
            last: !root.showUnavailable
            Layout.fillWidth: true
            implicitHeight: unavailableHeader.implicitHeight + M3Tokens.padding.medium * 2

            M3.StateLayer {
                id: unavailState

                anchors.fill: parent
                color: M3Tokens.color.m3onSurface
                hovered: unavailMouse.containsMouse
                pressed: unavailMouse.pressed
            }

            MouseArea {
                id: unavailMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => unavailState.startRipple(mouse.x, mouse.y)
                onReleased: unavailState.finishRipple()
                onCanceled: unavailState.clearRipple()
                onClicked: root.showUnavailable = !root.showUnavailable
            }

            RowLayout {
                id: unavailableHeader
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: M3Tokens.padding.largeIncreased
                anchors.rightMargin: M3Tokens.padding.largeIncreased
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    text: "visibility_off"
                    iconSize: M3Tokens.size.iconS
                    color: M3Tokens.color.m3onSurfaceVariant
                }

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Unavailable or other compositor (%1)").arg(root.unavailableEntries.length)
                    color: M3Tokens.color.m3onSurfaceVariant
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                }

                MaterialSymbol {
                    text: root.showUnavailable ? "expand_less" : "expand_more"
                    iconSize: M3Tokens.size.iconS
                    color: M3Tokens.color.m3onSurfaceVariant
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
                implicitHeight: unavailContent.implicitHeight + M3Tokens.padding.medium * 2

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
                    anchors.leftMargin: M3Tokens.padding.largeIncreased
                    anchors.rightMargin: M3Tokens.padding.largeIncreased
                    spacing: M3Tokens.spacing.small

                    MaterialSymbol {
                        text: unavailRow.modelData.valid ? unavailRow.modelData.icon : "error_outline"
                        iconSize: M3Tokens.size.iconS
                        color: unavailRow.modelData.valid ? M3Tokens.color.m3onSurfaceVariant : M3Tokens.color.m3error
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: unavailRow.modelData.title
                            color: M3Tokens.color.m3onSurface
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: !unavailRow.modelData.valid
                                ? (unavailRow.modelData.error || I18n.tr("Missing file"))
                                : I18n.tr("Only used on %1").arg(unavailRow.modelData.compositor)
                            color: unavailRow.modelData.valid ? M3Tokens.color.m3onSurfaceVariant : M3Tokens.color.m3error
                            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                            elide: Text.ElideRight
                        }
                    }

                    M3.IconButton {
                        id: unavailDeleteBtn

                        visible: unavailRow.modelData.origin === "user"
                        size: "xs"
                        variant: "standard"
                        icon: "delete"
                        accessibleName: I18n.tr("Delete template")
                        enabled: !TemplateService.busy && PersonalizationConfig.ready
                        onClicked: {
                            if (unavailRow.modelData.members.length > 0)
                                root.deleteRequested(unavailRow.modelData.members[0]);
                        }
                        PopupToolTip {
                            extraVisibleCondition: unavailDeleteBtn.hovered
                            text: unavailDeleteBtn.accessibleName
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
