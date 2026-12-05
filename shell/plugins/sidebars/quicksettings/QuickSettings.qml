import QtQuick
import qs.services
import qs.commons
import qs.ui

Item {
    id: root

    property var screen: null
    property bool foreground: false
    readonly property string activeView: {
        switch (WidgetState.quickSettingsView) {
        case "network":
        case "bluetooth":
        case "idle":
        case "audio":
        case "microphone":
        case "night":
        case "settings":
            return WidgetState.quickSettingsView;
        default:
            return "settings";
        }
    }
    readonly property bool readyForPresentation: settingsLoader.active && settingsLoader.status === Loader.Ready
                                                 && settingsLoader.item !== null
    readonly property real desiredHeight: settingsLoader.item ? settingsLoader.item.desiredHeight : 520

    Loader {
        id: settingsLoader

        anchors.fill: parent
        active: true
        asynchronous: true
        sourceComponent: settingsComponent
    }

    Component {
        id: settingsComponent

        SettingsContent {
            screen: root.screen
            foreground: root.foreground
            activeSubView: root.activeView === "settings" ? "" : root.activeView
        }
    }
}
