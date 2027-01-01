pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.services.shell
import qs.services.surfaces
import qs.services.theme
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences
import "../nav"
import "../sections"
import qs.ui.containers

// Theme page (M3 Expressive × Noctalia density): 4 orthogonal sub-tabs:
// Colors | Surfaces & Motion | Desktop & Fonts | Templates.
// Profile avatar/banner relocated here from retired AccountPage.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("theme")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false
    property var pendingDeleteTemplate: null
    property string activeTab: "colors"

    readonly property var tabOptions: [
        {
            "label": I18n.tr("Colors"),
            "icon": "palette",
            "value": "colors"
        },
        {
            "label": I18n.tr("Surfaces & Motion"),
            "icon": "animation",
            "value": "surfaces"
        },
        {
            "label": I18n.tr("Desktop & Fonts"),
            "icon": "tune",
            "value": "desktop"
        },
        {
            "label": I18n.tr("Templates"),
            "icon": "dashboard_customize",
            "value": "templates"
        }
    ]

    readonly property int activeTabIndex: {
        for (let i = 0; i < root.tabOptions.length; ++i) {
            if (root.tabOptions[i].value === root.activeTab)
                return i;
        }
        return 0;
    }

    function showTab(tab) {
        const valid = tab === "surfaces" || tab === "desktop" || tab === "templates" ? tab : "colors";
        if (valid !== "templates" && templatesTabLoader.item)
            templatesTabLoader.item.dismissAddForm();
        if (root.activeTab === valid)
            return;
        root.activeTab = valid;
        root.flickable.contentY = root.flickable.originY;
    }

    function tabForAnchor(anchorId) {
        if (anchorId === "theme.section.matugen-template-generation")
            return "templates";
        if (anchorId === "theme.section.m3-expressive"
                || anchorId === "theme.section.transparency-and-blur"
                || anchorId === "theme.section.surfaces")
            return "surfaces";
        if (anchorId === "theme.section.profile"
                || anchorId === "theme.section.lock-screen"
                || anchorId === "theme.section.cursor-theme"
                || anchorId === "theme.section.icon-theme"
                || anchorId === "theme.section.fonts")
            return "desktop";
        return "colors";
    }

    function syncTabFromSearch() {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        if (id.indexOf("theme.section.") === 0)
            root.showTab(root.tabForAnchor(id));
    }

    function openSearchPath(path, serial) {
        const targetId = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        const nextTab = root.tabForAnchor(targetId);
        root.showTab(nextTab);
        if (nextTab === "colors" && !colorsTabLoader.item)
            return "loading";
        if (nextTab === "surfaces" && !surfacesTabLoader.item)
            return "loading";
        if (nextTab === "desktop" && !desktopTabLoader.item)
            return "loading";
        if (nextTab === "templates" && !templatesTabLoader.item)
            return "loading";
        return "ready";
    }

    function requestTemplateDeletion(template) {
        root.pendingDeleteTemplate = template;
        if (templateDialogLoader.item)
            templateDialogLoader.item.open();
    }

    function closeChildWindows() {
        if (desktopTabLoader.item && typeof desktopTabLoader.item.closeChildWindows === "function")
            desktopTabLoader.item.closeChildWindows();
        if (templatesTabLoader.item && typeof templatesTabLoader.item.closeChildWindows === "function")
            templatesTabLoader.item.closeChildWindows();
        if (templateDialogLoader.item)
            templateDialogLoader.item.close();
    }

    Component.onCompleted: {
        root.syncTabFromSearch();
        CompositorDriver.refreshConfig();
        deferredThemeScanTimer.start();
    }

    Component.onDestruction: deferredThemeScanTimer.stop()

    component PreviewSegmentGroup: Item {
        id: previewGroup

        property bool selected: false
        property bool darkPreview: false
        // Fixed schematic thumbnail fills so Light stays light in dark mode and vice versa.
        property color normalFill: darkPreview ? Qt.hsla(0.75, 0.04, 0.36, 1) : Qt.hsla(0.75, 0.04, 0.87, 1)
        property color selectedFill: M3Tokens.color.m3primary
        property color checkColor: M3Tokens.color.m3onPrimary

        implicitWidth: M3Tokens.dp(260)
        implicitHeight: M3Tokens.dp(34)

        readonly property real gap: M3Tokens.dp(3)
        readonly property real firstWidth: Math.round(width * 0.315)
        readonly property real middleWidth: Math.round(width * 0.34)
        readonly property real lastWidth: width - firstWidth - middleWidth - gap * 2

        Rectangle {
            x: 0
            y: 0
            width: previewGroup.firstWidth
            height: previewGroup.height
            radius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            color: previewGroup.selected ? previewGroup.selectedFill : previewGroup.normalFill
            opacity: previewGroup.selected ? 1 : 0.82
            antialiasing: true

            MaterialSymbol {
                anchors.centerIn: parent
                text: "check"
                iconSize: M3Tokens.dp(16)
                fill: 1
                color: previewGroup.checkColor
                visible: previewGroup.selected
            }
        }

        Rectangle {
            x: previewGroup.firstWidth + previewGroup.gap
            y: 0
            width: previewGroup.middleWidth
            height: previewGroup.height
            radius: M3Tokens.shape.extraSmall
            color: previewGroup.normalFill
            opacity: 0.82
            antialiasing: true
        }

        Rectangle {
            x: previewGroup.firstWidth + previewGroup.middleWidth + previewGroup.gap * 2
            y: 0
            width: previewGroup.lastWidth
            height: previewGroup.height
            topLeftRadius: M3Tokens.shape.extraSmall
            bottomLeftRadius: M3Tokens.shape.extraSmall
            topRightRadius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            bottomRightRadius: M3Tokens.resolvedRadius(M3Tokens.shape.full, width, height)
            color: previewGroup.normalFill
            opacity: 0.82
            antialiasing: true
        }
    }

    component ThemePreviewCard: M3.Surface {
        id: themeCard

        required property string mode
        required property string title
        property bool darkPreview: false
        readonly property bool active: PersonalizationConfig.themeMode === mode
        readonly property color selectedAccent: M3Tokens.color.m3primary
        readonly property color selectedOnAccent: M3Tokens.color.m3onPrimary
        readonly property color previewSurface: darkPreview ? Qt.hsla(0.75, 0.04, 0.17, 1) : Qt.hsla(0.95, 0.12, 0.98, 1)
        readonly property color avatarFill: darkPreview ? Qt.hsla(0.75, 0.03, 0.52, 1) : Qt.hsla(0.75, 0.04, 0.87, 1)
        readonly property color placeholderFill: darkPreview ? Qt.hsla(0.75, 0.04, 0.55, 1) : Qt.hsla(0.75, 0.04, 0.86, 1)
        readonly property color placeholderAltFill: darkPreview ? Qt.hsla(0.75, 0.03, 0.45, 1) : Qt.hsla(0.75, 0.04, 0.82, 1)
        readonly property color waveFill: active ? selectedAccent : (darkPreview ? Qt.hsla(0.75, 0.04, 0.54, 1) : Qt.hsla(0.75, 0.04, 0.80, 1))
        readonly property color trackFill: darkPreview ? Qt.hsla(0.75, 0.04, 0.42, 1) : Qt.hsla(0.75, 0.04, 0.83, 1)
        readonly property color labelText: active ? selectedOnAccent : M3Tokens.color.m3onSurface

        signal clicked

        Layout.preferredWidth: M3Tokens.dp(288)
        Layout.preferredHeight: M3Tokens.dp(176)
        Layout.fillWidth: true
        surfaceColor: active ? selectedAccent : M3Tokens.color.m3surfaceContainer
        radius: cardMouse.pressed ? M3Tokens.shape.medium : M3Tokens.shape.largeIncreased
        scale: cardMouse.pressed ? 0.985 : 1

        Behavior on scale {
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

        M3.Label {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: M3Tokens.dp(36)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            role: "labelLarge"
            emphasized: themeCard.active
            text: themeCard.title
            color: themeCard.labelText
        }

        Rectangle {
            id: previewPane

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: M3Tokens.padding.medium
            anchors.rightMargin: M3Tokens.padding.medium
            anchors.topMargin: M3Tokens.padding.medium
            anchors.bottomMargin: M3Tokens.dp(38)
            radius: M3Tokens.innerRadius(M3Tokens.shape.largeIncreased, M3Tokens.padding.medium)
            color: themeCard.previewSurface

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: M3Tokens.padding.medium
                spacing: M3Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.small

                    Rectangle {
                        Layout.preferredWidth: M3Tokens.dp(40)
                        Layout.preferredHeight: M3Tokens.dp(40)
                        radius: M3Tokens.shape.full
                        color: themeCard.avatarFill
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: M3Tokens.spacing.extraSmall

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.rightMargin: M3Tokens.dp(24)
                            Layout.preferredHeight: M3Tokens.dp(14)
                            radius: M3Tokens.shape.extraSmall
                            color: themeCard.placeholderFill
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.rightMargin: M3Tokens.dp(56)
                            Layout.preferredHeight: M3Tokens.dp(12)
                            radius: M3Tokens.shape.extraSmall
                            color: themeCard.placeholderAltFill
                        }
                    }
                }

                MiniMaterialWaveLine {
                    Layout.fillWidth: true
                    Layout.preferredHeight: M3Tokens.dp(18)
                    waveColor: themeCard.waveFill
                    trackColor: themeCard.trackFill
                    trackOpacity: themeCard.darkPreview ? 0.42 : 0.54
                    wavePortion: 0.72
                    phaseDuration: 1600
                    flowing: themeCard.active && root.presentationActive && !root.flickable.moving && !M3Motion.reducedMotion
                    endDotColor: themeCard.waveFill
                }

                Item {
                    Layout.fillHeight: true
                }

                PreviewSegmentGroup {
                    Layout.fillWidth: true
                    Layout.preferredHeight: M3Tokens.dp(30)
                    selected: themeCard.active
                    darkPreview: themeCard.darkPreview
                    selectedFill: themeCard.selectedAccent
                    checkColor: themeCard.selectedOnAccent
                }
            }
        }

        M3.StateLayer {
            id: cardState
            anchors.fill: parent
            color: themeCard.active ? themeCard.selectedOnAccent : M3Tokens.color.m3onSurface
            hovered: cardMouse.containsMouse
            pressed: cardMouse.pressed
        }

        MouseArea {
            id: cardMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => cardState.startRipple(mouse.x, mouse.y)
            onReleased: cardState.finishRipple()
            onCanceled: cardState.clearRipple()
            onClicked: themeCard.clicked()
        }
    }

    Item {
        id: contentRoot

        width: parent.width
        implicitHeight: pageColumn.implicitHeight

        Connections {
            target: SettingsSearch
            function onSearchTargetChanged() {
                root.syncTabFromSearch();
            }
        }

        Timer {
            id: deferredThemeScanTimer
            interval: 250
            repeat: false
            onTriggered: IconThemeService.ensureAvailableThemes()
        }

        ColumnLayout {
            id: pageColumn

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: root.cappedWidth
            spacing: M3Tokens.spacing.medium

            // Sub-tab switcher (M3E Connected ButtonGroup): matches GeneralBarPage.
            M3.ButtonGroup {
                id: themeTabBar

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

            // Tab 1: Colors (lazy-loaded async)
            Loader {
                id: colorsTabLoader

                Layout.fillWidth: true
                active: root.activeTab === "colors"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: ColumnLayout {
                    width: colorsTabLoader.width
                    spacing: M3Tokens.dp(2)

                    InlineStatusBanner {
                        Layout.fillWidth: true
                        visible: UiPreferences.systemThemeLastError !== ""
                        tone: "error"
                        message: I18n.tr("Unable to sync the system color scheme")
                        PopupToolTip {
                            extraVisibleCondition: systemThemeErrorHover.hovered
                            text: UiPreferences.systemThemeLastError
                        }
                        HoverHandler {
                            id: systemThemeErrorHover
                        }
                    }

                    RowLayout {
                        Layout.topMargin: M3Tokens.padding.extraSmall
                        Layout.bottomMargin: M3Tokens.padding.small
                        Layout.fillWidth: true
                        spacing: M3Tokens.spacing.medium

                        ThemePreviewCard {
                            title: I18n.tr("Light")
                            mode: "light"
                            darkPreview: false
                            onClicked: ThemeService.setThemeMode("light")
                        }

                        ThemePreviewCard {
                            title: I18n.tr("Dark")
                            mode: "dark"
                            darkPreview: true
                            onClicked: ThemeService.setThemeMode("dark")
                        }
                    }

                    ThemeColorSchemeSection {}
                }
            }

            // Tab 2: Surfaces & Motion (lazy-loaded async)
            Loader {
                id: surfacesTabLoader

                Layout.fillWidth: true
                active: root.activeTab === "surfaces"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: ColumnLayout {
                    width: surfacesTabLoader.width
                    spacing: M3Tokens.dp(2)

                    ThemeMotionSection {}

                    ThemeTransparencySection {}

                    ThemeSurfacesSection {}
                }
            }

            // Tab 3: Desktop & Fonts (lazy-loaded async)
            Loader {
                id: desktopTabLoader

                Layout.fillWidth: true
                active: root.activeTab === "desktop"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: ColumnLayout {
                    width: desktopTabLoader.width
                    spacing: M3Tokens.dp(2)

                    function closeChildWindows() {
                        profileSection.closeChildWindows();
                    }

                    ThemeProfileSection {
                        id: profileSection
                        parentModal: root.parentModal
                    }

                    ThemeSystemAppearanceSection {}

                    ThemeFontsSection {}
                }
            }

            // Tab 4: Templates (lazy-loaded async, released when leaving tab)
            Item {
                Layout.fillWidth: true
                visible: root.activeTab === "templates"
                implicitHeight: templatesTabLoader.item ? templatesTabLoader.item.implicitHeight : 0

                SettingsSearchAnchor {
                    target: templatesTabLoader
                    anchorId: "theme.section.matugen-template-generation"
                }

                Loader {
                    id: templatesTabLoader

                    active: root.activeTab === "templates"
                    visible: active
                    asynchronous: true
                    width: parent.width
                    onLoaded: SettingsSearch.retrySearch()
                    sourceComponent: ThemeTemplatesTab {
                        parentModal: root.parentModal
                        onDeleteRequested: template => root.requestTemplateDeletion(template)
                    }
                }
            }
        }

        Loader {
            id: templateDialogLoader

            active: root.pendingDeleteTemplate !== null
            onLoaded: {
                if (item && root.pendingDeleteTemplate)
                    item.open();
            }
            sourceComponent: MaterialDialog {
                id: templateDialog

                anchors.centerIn: Overlay.overlay
                width: Math.min(M3Tokens.dp(480), root.width - M3Tokens.padding.extraLargeIncreased)
                dialogTitle: root.pendingDeleteTemplate ? I18n.tr("Delete “%1”?").arg(root.pendingDeleteTemplate.title) : ""
                messageText: I18n.tr("Delete the template and its registration. Keep generated output files.")
                onClosed: root.pendingDeleteTemplate = null
                actionsComponent: Component {
                    RowLayout {
                        spacing: M3Tokens.spacing.small

                        Item {
                            Layout.fillWidth: true
                        }

                        M3.Button {
                            size: "s"
                            variant: "text"
                            text: I18n.tr("Cancel")
                            onClicked: templateDialog.close()
                        }

                        M3.Button {
                            size: "s"
                            variant: "filled"
                            tone: "error"
                            text: I18n.tr("Delete")
                            enabled: !TemplateService.busy && PersonalizationConfig.ready
                            onClicked: {
                                if (root.pendingDeleteTemplate)
                                    TemplateService.remove(root.pendingDeleteTemplate.id);
                                templateDialog.close();
                            }
                        }
                    }
                }
            }
        }
    }
}
