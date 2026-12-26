pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Theme page (M3 Expressive rebuild): Light/Dark preview cards with zero
// hardcoded hex values, dynamic color scheme extraction & M3ButtonGroup
// selector, Phase 5 Interface & Motion variant knobs (density, corner radius,
// motion scheme, reduced motion), transparency/blur, super key, lock screen,
// cursor/icon themes, fonts, and matugen templates.
NexusPageBase {
    id: root

    title: I18n.tr("Theme")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false
    property var pendingDeleteTemplate: null
    property string activeTab: "appearance"

    readonly property var tabOptions: [
        {
            "label": I18n.tr("Appearance"),
            "icon": "palette",
            "value": "appearance"
        },
        {
            "label": I18n.tr("Templates"),
            "icon": "dashboard_customize",
            "value": "templates"
        }
    ]

    function syncTabFromSearch() {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        if (id === "theme.section.matugen-template-generation")
            root.activeTab = "templates";
        else if (id.indexOf("theme.section.") === 0)
            root.activeTab = "appearance";
    }

    function requestTemplateDeletion(template) {
        root.pendingDeleteTemplate = template;
        templateDialog.open();
    }

    readonly property bool cursorSetupNeeded: CompositorDriver.hasConfigFeature("cursor") && CompositorDriver.configState("cursor") !== "ready" && (CompositorDriver.configState("cursor") !== "loading" || CompositorDriver.configFeatureError.length > 0)

    function closeChildWindows() {
        if (templatesTabLoader.item)
            templatesTabLoader.item.closeChildWindows();
        templateDialog.close();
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
        property color normalFill: darkPreview ? Qt.hsla(0.75, 0.04, 0.36, 1) : Qt.hsla(0.75, 0.04, 0.87, 1)
        property color selectedFill: M3Tokens.color.m3primary
        property color checkColor: M3Tokens.color.m3onPrimary

        implicitWidth: M3Tokens.dp(260)
        implicitHeight: M3Tokens.dp(34)

        readonly property real gap: M3Tokens.dp(3)
        readonly property real segmentHeight: height
        readonly property real firstWidth: Math.round(width * 0.315)
        readonly property real middleWidth: Math.round(width * 0.34)
        readonly property real lastWidth: width - firstWidth - middleWidth - gap * 2

        Rectangle {
            x: 0
            y: 0
            width: previewGroup.firstWidth
            height: previewGroup.segmentHeight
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
            height: previewGroup.segmentHeight
            radius: M3Tokens.shape.extraSmall
            color: previewGroup.normalFill
            opacity: 0.82
            antialiasing: true
        }

        Rectangle {
            x: previewGroup.firstWidth + previewGroup.middleWidth + previewGroup.gap * 2
            y: 0
            width: previewGroup.lastWidth
            height: previewGroup.segmentHeight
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
        Layout.preferredHeight: M3Tokens.dp(184)
        Layout.fillWidth: true
        surfaceColor: active ? selectedAccent : M3Tokens.color.m3surfaceContainer
        radius: cardMouse.pressed ? M3Tokens.shape.medium : M3Tokens.shape.largeIncreased
        scale: cardMouse.pressed ? 0.985 : 1

        Behavior on scale {
            M3.SpatialAnim {
                speed: M3Motion.fast
            }
        }

        StyledText {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: M3Tokens.dp(36)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: themeCard.title
            color: themeCard.labelText
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(themeCard.active ? M3Tokens.type.emphasized.labelLarge.size : M3Tokens.type.baseline.labelLarge.size)
            font.weight: themeCard.active ? M3Tokens.type.emphasized.labelLarge.weight : M3Tokens.type.baseline.labelLarge.weight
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

            Rectangle {
                x: M3Tokens.dp(14)
                y: M3Tokens.dp(12)
                width: M3Tokens.dp(44)
                height: M3Tokens.dp(44)
                radius: width / 2
                color: themeCard.avatarFill
            }

            Column {
                x: M3Tokens.dp(68)
                y: M3Tokens.dp(16)
                spacing: M3Tokens.spacing.small

                Rectangle {
                    width: Math.min(M3Tokens.dp(154), previewPane.width - M3Tokens.dp(88))
                    height: M3Tokens.dp(16)
                    radius: M3Tokens.shape.extraSmall
                    color: themeCard.placeholderFill
                }

                Rectangle {
                    width: Math.min(M3Tokens.dp(120), previewPane.width - M3Tokens.dp(112))
                    height: M3Tokens.dp(14)
                    radius: M3Tokens.shape.extraSmall
                    color: themeCard.placeholderAltFill
                }
            }

            MiniMaterialWaveLine {
                x: M3Tokens.dp(16)
                y: M3Tokens.dp(64)
                width: previewPane.width - M3Tokens.dp(32)
                height: M3Tokens.dp(18)
                waveColor: themeCard.waveFill
                trackColor: themeCard.trackFill
                trackOpacity: themeCard.darkPreview ? 0.42 : 0.54
                wavePortion: 0.72
                phaseDuration: 1600
                flowing: themeCard.active && root.presentationActive && !root.flickable.moving && !M3Motion.reducedMotion
                endDotColor: themeCard.waveFill
            }

            PreviewSegmentGroup {
                x: M3Tokens.dp(12)
                y: previewPane.height - height - M3Tokens.dp(8)
                width: previewPane.width - M3Tokens.dp(24)
                height: M3Tokens.dp(32)
                selected: themeCard.active
                darkPreview: themeCard.darkPreview
                selectedFill: themeCard.selectedAccent
                checkColor: themeCard.selectedOnAccent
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

    ColumnLayout {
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

        Timer {
            id: deferredThemeScanTimer
            interval: 250
            repeat: false
            onTriggered: IconThemeService.ensureAvailableThemes()
        }

        // Sub-tab switcher (M3E Connected ButtonGroup): Appearance | Templates
        M3.ButtonGroup {
            id: themeTabBar

            Layout.topMargin: M3Tokens.padding.extraSmall
            Layout.alignment: Qt.AlignLeft
            variant: "connected"
            size: "s"
            buttonVariant: "tonal"
            selectionMode: "single"
            selectionRequired: true
            selectedIndex: root.activeTab === "templates" ? 1 : 0
            model: root.tabOptions
            onItemClicked: idx => {
                const next = root.tabOptions[idx].value;
                if (next !== "templates" && templatesTabLoader.item)
                    templatesTabLoader.item.dismissAddForm();
                root.activeTab = next;
            }
        }

        ColumnLayout {
            id: appearanceTab

            visible: root.activeTab === "appearance"
            Layout.fillWidth: true
            spacing: M3Tokens.dp(2)

            // Cursor integration gate (compositors that support managed cursor config).
            Loader {
                Layout.fillWidth: true
                active: root.cursorSetupNeeded
                visible: active
                sourceComponent: CompositorSetupPrompt {
                    title: I18n.tr("Cursor integration")
                    description: I18n.tr("Create or connect the Nyxuri cursor configuration.")
                    compositorLabel: CompositorDriver.compositorLabel
                    integrationState: CompositorDriver.configState("cursor")
                    busy: CompositorDriver.configBusy && CompositorDriver.activeConfigFeature === "cursor"
                    blocked: CompositorDriver.configBusy
                    error: CompositorDriver.configFeatureError
                    onSetupRequested: CompositorDriver.setupConfig("cursor")
                }
            }

            // Theme mode preview pair — the page's visual anchor.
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

            ThemeColorSchemeSection {}

            ThemeMotionSection {}

            ThemeTransparencySection {}

            ThemeSurfacesSection {}

            ThemeSystemAppearanceSection {}

            ThemeFontsSection {}
        }

        // Templates sub-tab (lazy-loaded so opening Appearance skips TemplateGridSection).
        SettingsSearchAnchor {
            target: templatesTabLoader
            anchorId: "theme.section.matugen-template-generation"
        }

        Loader {
            id: templatesTabLoader

            active: root.activeTab === "templates"
            visible: active
            Layout.fillWidth: true
            sourceComponent: ThemeTemplatesTab {
                parentModal: root.parentModal
                onDeleteRequested: template => root.requestTemplateDeletion(template)
            }
        }

        MaterialDialog {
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
