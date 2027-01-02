pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.input
import qs.services.shell
import qs.services.surfaces
import qs.ui
import qs.commons.i18n
import "UmbrielPermissionsModel.js" as UmbrielPermissionsModel
import "UmbrielSettingsFormat.js" as UmbrielFormat
import qs.ui.m3 as M3
import qs.ui.preferences
import qs.ui.containers

// Umbriel compositor page (3 orthogonal sub-tabs):
// Displays | Integration & Shortcuts | Permissions & Config.
// Fixes missing PopupInputRegionService on Display mode select and replaces
// silent-revoke click rows with explicit 2-click inline confirmation.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("compositor-umbriel")

    readonly property Item searchLeaf: root.flickable
    readonly property var driver: CompositorDriver.sessionCompositor === "umbriel" ? CompositorDriver.activeDriver : null
    readonly property var displays: root.driver && root.driver.displays ? root.driver.displays : []
    readonly property bool overridesEnabled: !!(root.driver && root.driver.configOverridesEnabled)
    readonly property bool previewActive: !!(root.driver && root.driver.previewActive)
    readonly property int previewSecondsLeft: root.driver ? Number(root.driver.previewSecondsLeft || 0) : 0
    readonly property string configStatusNotice: root.driver ? String(root.driver.configStatusNotice || "") : ""
    readonly property var globalShortcutApplications: root.driver && root.driver.globalShortcutApplications ? root.driver.globalShortcutApplications : []
    readonly property bool globalShortcutsLoading: !!(root.driver && root.driver.globalShortcutsLoading)
    readonly property string globalShortcutsError: root.driver ? String(root.driver.globalShortcutsError || "") : ""
    readonly property var inputCapturePermissions: root.driver && root.driver.inputCapturePermissions ? root.driver.inputCapturePermissions : []
    readonly property bool inputCaptureLoading: !!(root.driver && root.driver.inputCaptureLoading)
    readonly property string inputCaptureError: root.driver ? String(root.driver.inputCaptureError || "") : ""

    property var parentModal: null
    property bool presentationActive: false
    property string activeTab: "displays"
    property string confirmRevokeKey: ""

    readonly property var tabOptions: [
        {
            "label": I18n.tr("Displays"),
            "icon": "monitor",
            "value": "displays"
        },
        {
            "label": I18n.tr("Integration"),
            "icon": "extension",
            "value": "integration"
        },
        {
            "label": I18n.tr("Permissions & Config"),
            "icon": "security",
            "value": "permissions"
        }
    ]

    readonly property int activeTabIndex: {
        for (let i = 0; i < root.tabOptions.length; ++i) {
            if (root.tabOptions[i].value === root.activeTab)
                return i;
        }
        return 0;
    }

    readonly property var integrationItems: [
        {
            "feature": "hot-corners",
            "icon": "touch_app",
            "title": I18n.tr("Hot corners integration"),
            "desc": I18n.tr("Disable Umbriel's built-in hot corners so Nyxuri Shell hot corners can take over.")
        },
        {
            "feature": "overview",
            "icon": "dashboard",
            "title": I18n.tr("Overview integration"),
            "desc": I18n.tr("Make the overview background transparent for Nyxuri's overview wallpaper.")
        },
        {
            "feature": "cursor",
            "icon": "arrow_selector_tool",
            "title": I18n.tr("Cursor integration"),
            "desc": I18n.tr("Create or connect the Nyxuri cursor configuration.")
        }
    ]

    function showTab(tab) {
        const valid = tab === "integration" || tab === "permissions" ? tab : "displays";
        root.confirmRevokeKey = "";
        if (root.activeTab === valid)
            return;
        root.activeTab = valid;
        root.flickable.contentY = root.flickable.originY;
    }

    function tabForAnchor(anchorId) {
        if (anchorId === "compositor-umbriel.section.integration")
            return "integration";
        if (anchorId === "compositor-umbriel.section.permissions")
            return "permissions";
        return "displays";
    }

    function syncTabFromSearch() {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        if (id.indexOf("compositor-umbriel.section.") === 0)
            root.showTab(root.tabForAnchor(id));
    }

    function openSearchPath(path, serial) {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        const targetTab = root.tabForAnchor(id);
        root.showTab(targetTab);
        const loader = targetTab === "integration" ? integrationTabLoader
            : (targetTab === "permissions" ? permissionsTabLoader : displaysTabLoader);
        if (loader && !loader.item)
            return "loading";
        return "ready";
    }

    function stateLabel(state) { return UmbrielFormat.stateLabel(state, I18n.tr); }
    function applicationName(application) { return UmbrielFormat.applicationName(application, I18n.tr); }
    function globalShortcutSubtext(application) { return UmbrielFormat.globalShortcutSubtext(application, I18n.tr); }
    function capabilityText(mask) {
        return UmbrielFormat.capabilityText(UmbrielPermissionsModel.inputCaptureCapabilityKeys(mask), I18n.tr);
    }
    function persistText(mode) {
        return UmbrielFormat.persistText(UmbrielPermissionsModel.inputCapturePersistModeKey(mode), I18n.tr);
    }

    function inputCaptureSubtext(permission) {
        return root.capabilityText(permission.capabilities) + " · " + root.persistText(permission.persistMode);
    }

    Component.onCompleted: {
        root.syncTabFromSearch();
        CompositorDriver.refreshConfig();
        if (root.driver && typeof root.driver.refreshPermissions === "function")
            root.driver.refreshPermissions();
    }

    Item {
        width: parent.width
        implicitHeight: pageColumn.implicitHeight

        ColumnLayout {
            id: pageColumn

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: root.cappedWidth
            spacing: M3Tokens.spacing.medium

            Connections {
                target: SettingsSearch
                function onSearchTargetChanged() {
                    root.syncTabFromSearch();
                }
            }

            Connections {
                target: CompositorDriver

                function onConnectedChanged() {
                    if (CompositorDriver.connected && root.driver) {
                        CompositorDriver.refreshConfig();
                        if (typeof root.driver.refreshPermissions === "function")
                            root.driver.refreshPermissions();
                    }
                }
            }

            M3.ButtonGroup {
                id: umbrielTabBar

                Layout.topMargin: M3Tokens.padding.extraSmall
                Layout.alignment: Qt.AlignLeft
                variant: "connected"
                size: "s"
                buttonVariant: "tonal"
                selectionMode: "single"
                selectionRequired: true
                selectedIndex: root.activeTabIndex
                model: root.tabOptions
                onItemClicked: idx => root.showTab(String(root.tabOptions[idx].value))
            }

            // Tab 1: Displays
            Loader {
                id: displaysTabLoader

                Layout.fillWidth: true
                active: root.activeTab === "displays"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: Component {
                    ColumnLayout {
                        width: displaysTabLoader.width
                        spacing: M3Tokens.dp(2)

                InlineStatusBanner {
                    Layout.fillWidth: true
                    Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                    visible: root.previewActive
                    tone: "warning"
                    message: I18n.tr("Display changes will revert in %1 seconds unless confirmed.").arg(root.previewSecondsLeft)
                }

                PreferenceGroup {
                    visible: root.previewActive

                    ConnectedRect {
                        Layout.fillWidth: true
                        implicitHeight: previewActions.implicitHeight + M3Tokens.padding.medium * 2

                        RowLayout {
                            id: previewActions
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: M3Tokens.padding.largeIncreased
                            anchors.rightMargin: M3Tokens.padding.largeIncreased
                            spacing: M3Tokens.spacing.small

                            Item {
                                Layout.fillWidth: true
                            }

                            M3.Button {
                                size: "s"
                                variant: "tonal"
                                icon: "undo"
                                text: I18n.tr("Revert display changes")
                                onClicked: {
                                    if (root.driver && typeof root.driver.revertDisplayPreview === "function")
                                        root.driver.revertDisplayPreview();
                                }
                            }

                            M3.Button {
                                size: "s"
                                variant: "filled"
                                icon: "check"
                                text: I18n.tr("Keep display changes")
                                onClicked: {
                                    if (root.driver && typeof root.driver.confirmDisplayPreview === "function")
                                        root.driver.confirmDisplayPreview();
                                }
                            }
                        }
                    }
                }

                InlineStatusBanner {
                    Layout.fillWidth: true
                    Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                    visible: root.configStatusNotice.length > 0 && !root.overridesEnabled
                    tone: "info"
                    message: root.configStatusNotice
                }

                InlineStatusBanner {
                    Layout.fillWidth: true
                    Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                    visible: root.driver !== null && root.driver.configError.length > 0
                    tone: "error"
                    message: root.driver ? root.driver.configError : ""
                }

                PreferenceHeader {
                    id: displaysHeader

                    first: true
                    text: I18n.tr("Displays")

                    SettingsSearchAnchor {
                        target: displaysHeader
                        anchorId: "compositor-umbriel.section.displays"
                    }
                }

                PreferenceGroup {
                    visible: root.displays.length === 0

                    PreferenceInfo {
                        icon: "monitor"
                        label: I18n.tr("No displays detected")
                    }
                }

                Repeater {
                    model: root.displays

                    delegate: ColumnLayout {
                        required property var modelData
                        required property int index

                        Layout.fillWidth: true
                        Layout.topMargin: index === 0 ? 0 : M3Tokens.spacing.medium
                        spacing: M3Tokens.dp(2)

                        PreferenceGroup {
                            PreferenceInfo {
                                icon: "monitor"
                                label: modelData.name + (modelData.label.length > 0 ? " · " + modelData.label : "")
                                value: modelData.mode
                                subtext: [Math.round(modelData.scale * 100) + "%", modelData.transform, modelData.hdr_active ? "HDR" : ""].filter(part => part.length > 0).join(" · ")
                            }

                            PreferenceSelect {
                                label: I18n.tr("Display mode")
                                icon: "aspect_ratio"
                                model: modelData.modes
                                currentValue: modelData.mode
                                enabled: root.overridesEnabled && !root.previewActive
                                inputRegionService: PopupInputRegionService
                                onSelected: value => {
                                    if (root.driver && typeof root.driver.previewDisplay === "function")
                                        root.driver.previewDisplay(modelData.configKey, "mode", String(value));
                                }
                            }

                            PreferenceToggle {
                                icon: "sync"
                                text: I18n.tr("Variable refresh rate")
                                checked: modelData.vrr !== "disabled"
                                enabled: root.overridesEnabled && !root.previewActive
                                onToggled: checked => {
                                    if (root.driver && typeof root.driver.setDisplay === "function")
                                        root.driver.setDisplay(modelData.configKey, "vrr", checked ? "always" : "disabled");
                                }
                            }

                            PreferenceToggle {
                                icon: "bolt"
                                text: I18n.tr("Tearing")
                                checked: modelData.tearing
                                enabled: root.overridesEnabled && !root.previewActive
                                onToggled: checked => {
                                    if (root.driver && typeof root.driver.setDisplay === "function")
                                        root.driver.setDisplay(modelData.configKey, "tearing", checked);
                                }
                            }

                            PreferenceToggle {
                                icon: "brightness_high"
                                text: I18n.tr("HDR")
                                checked: modelData.hdr !== "off"
                                enabled: root.overridesEnabled && !root.previewActive
                                onToggled: checked => {
                                    if (root.driver && typeof root.driver.setDisplay === "function")
                                        root.driver.setDisplay(modelData.configKey, "hdr", checked ? "auto" : "off");
                                }
                            }

                            PreferenceToggle {
                                icon: "memory"
                                text: I18n.tr("Direct scanout")
                                checked: modelData.direct_scanout
                                enabled: root.overridesEnabled && !root.previewActive
                                onToggled: checked => {
                                    if (root.driver && typeof root.driver.setDisplay === "function")
                                        root.driver.setDisplay(modelData.configKey, "direct_scanout", checked);
                                }
                            }
                        }
                    }
                }
                }
                }
            }

            // Tab 2: Integration & Shortcuts
            Loader {
                id: integrationTabLoader

                Layout.fillWidth: true
                active: root.activeTab === "integration"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: Component {
                    ColumnLayout {
                        width: integrationTabLoader.width
                        spacing: M3Tokens.dp(2)

                InlineStatusBanner {
                    Layout.fillWidth: true
                    Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                    visible: CompositorDriver.configFeatureError.length > 0
                    tone: "error"
                    message: CompositorDriver.configFeatureError
                }

                PreferenceHeader {
                    first: true
                    text: I18n.tr("Session and connection")
                }

                PreferenceGroup {
                    PreferenceAction {
                        icon: "hub"
                        text: I18n.tr("Umbriel IPC")
                        subtext: !CompositorDriver.available
                            ? I18n.tr("Umbriel session not detected")
                            : CompositorDriver.connected ? I18n.tr("Connected") : CompositorDriver.reconnecting ? I18n.tr("Reconnecting") : I18n.tr("Disconnected")
                        trailingIcon: CompositorDriver.available && !CompositorDriver.connected ? "restart_alt" : ""
                        onClicked: {
                            if (CompositorDriver.available && !CompositorDriver.connected)
                                CompositorDriver.reconnect();
                        }
                    }
                }

                PreferenceHeader {
                    visible: root.overridesEnabled
                    text: I18n.tr("Integration")

                    M3.IconButton {
                        id: refreshConfigBtn
                        size: "xs"
                        variant: "standard"
                        icon: "refresh"
                        accessibleName: I18n.tr("Refresh")
                        onClicked: CompositorDriver.refreshConfig()

                        PopupToolTip {
                            extraVisibleCondition: refreshConfigBtn.hovered
                            text: refreshConfigBtn.accessibleName
                        }
                    }
                }

                PreferenceGroup {
                    id: integrationGroup
                    visible: root.overridesEnabled

                    SettingsSearchAnchor {
                        target: integrationGroup
                        anchorId: "compositor-umbriel.section.integration"
                    }

                    Repeater {
                        model: root.integrationItems

                        delegate: ConnectedRect {
                            id: featureRow

                            required property var modelData
                            readonly property string state: CompositorDriver.configState(modelData.feature)
                            readonly property bool ready: state === "ready"
                            readonly property bool busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === modelData.feature
                            readonly property bool actionable: !ready && state !== "unsupported" && state !== "loading"

                            Layout.fillWidth: true
                            implicitHeight: Math.max(M3Tokens.dp(60), featureLayout.implicitHeight + M3Tokens.padding.medium * 2)

                            RowLayout {
                                id: featureLayout

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: M3Tokens.padding.largeIncreased
                                anchors.rightMargin: M3Tokens.padding.largeIncreased
                                spacing: M3Tokens.spacing.small

                                MaterialSymbol {
                                    text: featureRow.ready ? "check_circle" : featureRow.modelData.icon
                                    iconSize: M3Tokens.size.iconM
                                    fill: 1
                                    color: featureRow.ready ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: featureRow.modelData.title
                                        color: M3Tokens.color.m3onSurface
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                        font.weight: M3Tokens.type.baseline.bodyMedium.weight
                                        elide: Text.ElideRight
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: featureRow.modelData.desc
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                        elide: Text.ElideRight
                                    }
                                }

                                StyledText {
                                    visible: !featureRow.actionable && !featureRow.busy
                                    text: root.stateLabel(featureRow.state)
                                    color: featureRow.ready ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelMedium.size)
                                    font.weight: M3Tokens.type.baseline.labelMedium.weight
                                }

                                M3.LoadingIndicator {
                                    visible: featureRow.busy
                                    size: M3Tokens.dp(18)
                                    running: visible
                                    contained: false
                                }

                                M3.Button {
                                    visible: featureRow.actionable && !featureRow.busy
                                    size: "xs"
                                    variant: "tonal"
                                    enabled: !CompositorDriver.configBusy
                                    text: I18n.tr("Configure")
                                    onClicked: CompositorDriver.setupConfig(featureRow.modelData.feature)
                                }
                            }
                        }
                    }
                }

                PreferenceHeader {
                    text: I18n.tr("Shortcuts")
                }

                PreferenceGroup {
                    PreferenceAction {
                        icon: "keyboard"
                        text: I18n.tr("Shortcut map")
                        subtext: I18n.tr("View parsed Umbriel TOML key bindings")
                        trailingIcon: "open_in_new"
                        onClicked: ShortcutMapService.open()
                    }
                }
                }
                }
            }

            // Tab 3: Permissions & Config
            Loader {
                id: permissionsTabLoader

                Layout.fillWidth: true
                active: root.activeTab === "permissions"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: Component {
                    ColumnLayout {
                        width: permissionsTabLoader.width
                        spacing: M3Tokens.dp(2)

                InlineStatusBanner {
                    Layout.fillWidth: true
                    Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                    visible: root.globalShortcutsError.length > 0
                    tone: "error"
                    message: root.globalShortcutsError
                }

                InlineStatusBanner {
                    Layout.fillWidth: true
                    Layout.bottomMargin: visible ? M3Tokens.spacing.extraSmall : 0
                    visible: root.inputCaptureError.length > 0
                    tone: "error"
                    message: root.inputCaptureError
                }

                PreferenceHeader {
                    id: globalShortcutsHeader

                    first: true
                    text: I18n.tr("Global shortcuts")

                    SettingsSearchAnchor {
                        target: globalShortcutsHeader
                        anchorId: "compositor-umbriel.section.permissions"
                    }

                    M3.IconButton {
                        id: refreshPermsBtn
                        size: "xs"
                        variant: "standard"
                        icon: "refresh"
                        accessibleName: I18n.tr("Refresh")
                        onClicked: {
                            root.confirmRevokeKey = "";
                            if (root.driver && typeof root.driver.refreshPermissions === "function")
                                root.driver.refreshPermissions();
                        }

                        PopupToolTip {
                            extraVisibleCondition: refreshPermsBtn.hovered
                            text: refreshPermsBtn.accessibleName
                        }
                    }
                }

                PreferenceGroup {
                    PreferenceAction {
                        icon: "tune"
                        text: I18n.tr("Open global shortcut editor")
                        trailingIcon: "open_in_new"
                        onClicked: {
                            if (root.driver && typeof root.driver.openGlobalShortcutEditor === "function")
                                root.driver.openGlobalShortcutEditor();
                        }
                    }

                    PreferenceInfo {
                        visible: root.globalShortcutsLoading && root.globalShortcutApplications.length === 0
                        icon: "hourglass_top"
                        label: I18n.tr("Loading…")
                    }

                    PreferenceInfo {
                        visible: !root.globalShortcutsLoading && root.globalShortcutApplications.length === 0 && root.globalShortcutsError.length === 0
                        icon: "keyboard"
                        label: I18n.tr("No global shortcut approvals")
                    }

                    Repeater {
                        model: root.globalShortcutApplications

                        delegate: ConnectedRect {
                            id: shortcutRow

                            required property var modelData
                            readonly property string key: "gs:" + String(modelData.application || "")
                            readonly property bool confirming: root.confirmRevokeKey === key

                            Layout.fillWidth: true
                            implicitHeight: Math.max(M3Tokens.dp(56), shortcutLayout.implicitHeight + M3Tokens.padding.medium * 2)

                            RowLayout {
                                id: shortcutLayout
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: M3Tokens.padding.largeIncreased
                                anchors.rightMargin: M3Tokens.padding.largeIncreased
                                spacing: M3Tokens.spacing.small

                                MaterialSymbol {
                                    text: shortcutRow.modelData.live ? "sensors" : "history"
                                    iconSize: M3Tokens.size.iconM
                                    fill: 1
                                    color: M3Tokens.color.m3onSurfaceVariant
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.applicationName(shortcutRow.modelData.application)
                                        color: M3Tokens.color.m3onSurface
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                        elide: Text.ElideRight
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.globalShortcutSubtext(shortcutRow.modelData)
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                        elide: Text.ElideRight
                                    }
                                }

                                M3.Button {
                                    visible: shortcutRow.confirming
                                    size: "xs"
                                    variant: "text"
                                    text: I18n.tr("Cancel")
                                    onClicked: root.confirmRevokeKey = ""
                                }

                                M3.Button {
                                    size: "xs"
                                    variant: shortcutRow.confirming ? "filled" : "text"
                                    tone: "error"
                                    icon: "delete"
                                    text: shortcutRow.confirming ? I18n.tr("Confirm") : I18n.tr("Revoke")
                                    onClicked: {
                                        if (!shortcutRow.confirming) {
                                            root.confirmRevokeKey = shortcutRow.key;
                                            return;
                                        }
                                        root.confirmRevokeKey = "";
                                        if (root.driver && typeof root.driver.revokeGlobalShortcut === "function")
                                            root.driver.revokeGlobalShortcut(shortcutRow.modelData.application);
                                    }
                                }
                            }
                        }
                    }
                }

                PreferenceHeader {
                    text: I18n.tr("Input capture")
                }

                PreferenceGroup {
                    PreferenceInfo {
                        visible: root.inputCaptureLoading && root.inputCapturePermissions.length === 0
                        icon: "hourglass_top"
                        label: I18n.tr("Loading…")
                    }

                    PreferenceInfo {
                        visible: !root.inputCaptureLoading && root.inputCapturePermissions.length === 0 && root.inputCaptureError.length === 0
                        icon: "sensors"
                        label: I18n.tr("No input capture grants")
                    }

                    Repeater {
                        model: root.inputCapturePermissions

                        delegate: ConnectedRect {
                            id: captureRow

                            required property var modelData
                            readonly property string key: "ic:" + String(modelData.id || "")
                            readonly property bool confirming: root.confirmRevokeKey === key

                            Layout.fillWidth: true
                            implicitHeight: Math.max(M3Tokens.dp(56), captureLayout.implicitHeight + M3Tokens.padding.medium * 2)

                            RowLayout {
                                id: captureLayout
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: M3Tokens.padding.largeIncreased
                                anchors.rightMargin: M3Tokens.padding.largeIncreased
                                spacing: M3Tokens.spacing.small

                                MaterialSymbol {
                                    text: "sensors"
                                    iconSize: M3Tokens.size.iconM
                                    fill: 1
                                    color: M3Tokens.color.m3onSurfaceVariant
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.applicationName(captureRow.modelData.application)
                                        color: M3Tokens.color.m3onSurface
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodyMedium.size)
                                        elide: Text.ElideRight
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.inputCaptureSubtext(captureRow.modelData)
                                        color: M3Tokens.color.m3onSurfaceVariant
                                        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                                        elide: Text.ElideRight
                                    }
                                }

                                M3.Button {
                                    visible: captureRow.confirming
                                    size: "xs"
                                    variant: "text"
                                    text: I18n.tr("Cancel")
                                    onClicked: root.confirmRevokeKey = ""
                                }

                                M3.Button {
                                    size: "xs"
                                    variant: captureRow.confirming ? "filled" : "text"
                                    tone: "error"
                                    icon: "delete"
                                    text: captureRow.confirming ? I18n.tr("Confirm") : I18n.tr("Revoke")
                                    onClicked: {
                                        if (!captureRow.confirming) {
                                            root.confirmRevokeKey = captureRow.key;
                                            return;
                                        }
                                        root.confirmRevokeKey = "";
                                        if (root.driver && typeof root.driver.revokeInputCapturePermission === "function")
                                            root.driver.revokeInputCapturePermission(captureRow.modelData.id);
                                    }
                                }
                            }
                        }
                    }
                }

                PreferenceHeader {
                    text: I18n.tr("Capabilities and config")
                }

                PreferenceGroup {
                    PreferenceAction {
                        icon: "blur_on"
                        text: I18n.tr("Layer blur")
                        subtext: I18n.tr("Managed natively by Umbriel in appearance.toml and rules.toml")
                        trailingIcon: "open_in_new"
                        onClicked: ApplicationService.openUrl(Paths.fileUrl(Paths.xdgConfigHome + "/umbriel/appearance.toml"))
                    }

                    PreferenceInfo {
                        icon: "description"
                        label: I18n.tr("Configuration directory")
                        subtext: Paths.xdgConfigHome + "/umbriel/config.toml"
                    }

                    PreferenceInfo {
                        visible: root.overridesEnabled
                        icon: "tune"
                        label: I18n.tr("Overrides file")
                        subtext: root.driver ? String(root.driver.configOverridesPath || "") : ""
                    }
                }
                    }
                }
            }
        }
    }
}
