pragma Singleton
import QtQuick

QtObject {
    id: root

    property bool quickSettingsOpen: false
    property string quickSettingsView: "settings"
    property string quickSettingsScreenName: ""
    property bool dashboardSidebarOpen: false
    property string dashboardSidebarView: "info"
    property bool brightnessLocked: false
    property bool volumeLocked: false
    property bool micLocked: false
    property real lockedSinkVolume: -1

    // The shared host owns both panels on the same retained output.
    property string sidebarScreenName: ""
    property bool sidebarPresentationActive: false

    function sidebarHasPriority(screenName) {
        return screenName !== "" && sidebarPresentationActive && sidebarScreenName === screenName;
    }

    signal transientSurfacesDismissRequested
    signal soundLockShakeRequested

    function closeAllPopups() {
        quickSettingsOpen = false;
        dashboardSidebarOpen = false;
        transientSurfacesDismissRequested();
    }

    onQuickSettingsOpenChanged: {
        if (!quickSettingsOpen)
            quickSettingsScreenName = "";
    }
}
