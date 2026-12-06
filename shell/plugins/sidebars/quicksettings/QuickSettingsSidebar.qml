import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import "../common"

Item {
    id: root

    property var panelScreen: null
    property bool presentationAllowed: true
    readonly property bool requestedOpen: WidgetState.quickSettingsOpen
    readonly property bool onLeft: PersonalizationConfig.quickSettingsSidebarSide === "left"

    readonly property alias panelPresented: shade.panelPresented
    readonly property alias contentOperational: shade.contentOperational
    readonly property alias blurBackgroundItem: shade.blurBackgroundItem
    readonly property alias blurBackgroundItems: shade.blurBackgroundItems

    readonly property string activeSubView: {
        switch (WidgetState.quickSettingsView) {
        case "network":
        case "bluetooth":
        case "idle":
        case "audio":
        case "microphone":
        case "night":
            return WidgetState.quickSettingsView;
        default:
            return "";
        }
    }
    readonly property bool hasSubView: activeSubView.length > 0

    readonly property bool contentReady: quickSettingsLoader.status === Loader.Ready && quickSettingsLoader.item !== null && quickSettingsLoader.item.readyForPresentation

    function finishClosing() {
        mediaCard.closeOutputs();
        if (quickSettingsLoader.item) {
            quickSettingsLoader.item.editMode = false;
            quickSettingsLoader.item.closeMenus();
        }
        shade.finishClosing();
    }

    function containsPoint(hostX, hostY) {
        return shade.containsPoint(hostX, hostY);
    }

    onRequestedOpenChanged: {
        if (!requestedOpen) {
            mediaCard.closeOutputs();
            if (quickSettingsLoader.item)
                quickSettingsLoader.item.closeMenus();
        }
    }

    SidebarShadeFrame {
        id: shade

        anchors.fill: parent
        panelScreen: root.panelScreen
        onLeft: root.onLeft
        requestedOpen: root.requestedOpen
        presentationAllowed: root.presentationAllowed
        contentReady: root.contentReady
        minimumContentHeight: 360
        desiredContentHeight: {
            const pad = NexusStyle.padding.large * 2;
            const mediaH = mediaCard.implicitHeight;
            const qsH = quickSettingsLoader.item ? quickSettingsLoader.item.desiredHeight : 430;
            const baseH = pad + mediaH + NexusStyle.spacing.medium + qsH;
            return root.hasSubView ? Math.max(baseH, 600) : baseH;
        }
        onPresentationClosed: {
            if (quickSettingsLoader.item)
                quickSettingsLoader.item.editMode = false;
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: NexusStyle.padding.large
            spacing: NexusStyle.spacing.medium

            // Embedded M3 Expressive MediaPlayerCard inside the unified Shade
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: mediaCard.implicitHeight
                radius: NexusStyle.rounding.largeIncreased
                color: Appearance.m3colors.m3surfaceContainer
                clip: true

                MediaPlayerCard {
                    id: mediaCard

                    anchors.fill: parent
                    activeTracking: shade.contentOperational && !root.hasSubView
                    expanded: !PersonalizationConfig.sidebarMediaCardCompact
                }
            }

            Loader {
                id: quickSettingsLoader

                Layout.fillWidth: true
                Layout.fillHeight: true
                active: shade.contentRetained
                asynchronous: true
                sourceComponent: quickSettingsComponent
            }
        }

        // In-panel sliding detail dialog (Fork & Trim from iNiR ToggleDialog / WindowDialog)
        ShadeDialogOverlay {
            id: detailOverlay

            anchors.fill: parent
            z: 50
            show: shade.panelPresented && root.hasSubView
            backgroundHeight: Math.max(260, Math.min(height - NexusStyle.padding.large * 2, subViewLoader.item && subViewLoader.item.desiredContentHeight > 0 ? subViewLoader.item.desiredContentHeight + NexusStyle.padding.large * 2 : 460))
            onDismiss: WidgetState.quickSettingsView = "settings"

            Loader {
                id: subViewLoader

                Layout.fillWidth: true
                Layout.fillHeight: true
                active: shade.contentRetained && (root.hasSubView || detailOverlay.visible)
                sourceComponent: {
                    switch (root.activeSubView) {
                    case "network":
                        return subNetworkComponent;
                    case "bluetooth":
                        return subBluetoothComponent;
                    case "idle":
                        return subIdleComponent;
                    case "audio":
                        return subAudioComponent;
                    case "microphone":
                        return subMicrophoneComponent;
                    case "night":
                        return subNightComponent;
                    default:
                        return null;
                    }
                }
            }
        }
    }

    Component {
        id: quickSettingsComponent

        QuickSettings {
            screen: root.panelScreen
            foreground: shade.contentOperational && !root.hasSubView
        }
    }

    Component {
        id: subNetworkComponent

        NetworkContent {
            foreground: shade.contentOperational && root.activeSubView === "network"
        }
    }

    Component {
        id: subBluetoothComponent

        BluetoothContent {
            foreground: shade.contentOperational && root.activeSubView === "bluetooth"
        }
    }

    Component {
        id: subIdleComponent

        IdleContent {
            foreground: shade.contentOperational && root.activeSubView === "idle"
        }
    }

    Component {
        id: subAudioComponent

        AudioContent {
            foreground: shade.contentOperational && root.activeSubView === "audio"
        }
    }

    Component {
        id: subMicrophoneComponent

        MicrophoneContent {
            foreground: shade.contentOperational && root.activeSubView === "microphone"
        }
    }

    Component {
        id: subNightComponent

        NightModeContent {}
    }
}
