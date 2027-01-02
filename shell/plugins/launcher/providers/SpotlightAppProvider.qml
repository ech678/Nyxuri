pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.services
import qs.services.shell
import "SpotlightLocalSearch.js" as LocalSearch
import ".."

Item {
    id: root

    property string query: ""
    property var results: []
    property int limit: 50
    property string order: UiPreferences.spotlightAppOrder
    onOrderChanged: rebuild()

    function rebuild() {
        if (!active || LauncherState.externalDragActive)
            return;
        root.results = LocalSearch.appResults(ApplicationService.launcherApplications, query, {
            order: root.order,
            history: SpotlightAppUsage.records,
            now: Date.now(),
            limit: root.limit
        });
    }

    function execute(index) {
        const result = root.results[index];
        if (!result || !result.appObject || result.appObject.dragOnly)
            return false;
        return SpotlightAppUsage.launch(result.id);
    }

    property bool active: true
    onActiveChanged: rebuild()

    onQueryChanged: rebuild()
    onLimitChanged: rebuild()
    Component.onCompleted: rebuild()

    Connections {
        target: LauncherState
        function onExternalDragActiveChanged() {
            if (!LauncherState.externalDragActive)
                root.rebuild();
        }
    }

    Connections {
        target: UiPreferences
        function onSpotlightAppOrderChanged() {
            root.rebuild();
        }
    }
    Connections {
        target: SpotlightAppUsage
        function onReadyChanged() {
            if (SpotlightAppUsage.ready)
                root.rebuild();
        }
    }

    Connections {
        target: ApplicationService

        function onLauncherApplicationsChanged() {
            LocalSearch.clearAppSearchCache();
            root.rebuild();
        }
    }
}
