pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.services.shell
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import "settings"

// Bar & Island settings plugin root (pure M3 Expressive):
// - Compact multi-bar switcher header (BarManagerCard)
// - 4 orthogonal left-aligned tabs: Layout | Style | Widgets | Behavior
// - Consistent canonical 800dp width across every tab (zero layout jump)
// - Secondary tuning lives inside standard collapsed PreferenceCollapsibleGroups
Item {
    id: root

    readonly property bool rendersPageTitle: true
    property bool showCompactBack: false
    property int searchRequestSerial: -1
    readonly property var searchLeaf: currentSection === "overview" ? barPage.flickable : islandLoader.item ? (islandLoader.item.searchLeaf || islandLoader.item) : root
    property var parentModal: null
    property bool presentationActive: false

    signal compactBackRequested

    property string currentSection: "overview"
    property string barTab: "layout"
    property bool _styleActivated: false
    property bool _modulesActivated: false
    property bool _behaviorActivated: false

    onBarTabChanged: {
        if (root.barTab === "style")
            root._styleActivated = true;
        else if (root.barTab === "modules")
            root._modulesActivated = true;
        else if (root.barTab === "behavior")
            root._behaviorActivated = true;
    }

    property string widgetEditorUid: ""
    property string pendingIslandSection: ""

    readonly property var tabOptions: [
        {
            "label": I18n.tr("Layout"),
            "icon": "dock_to_bottom",
            "value": "layout"
        },
        {
            "label": I18n.tr("Style"),
            "icon": "palette",
            "value": "style"
        },
        {
            "label": I18n.tr("Widgets"),
            "icon": "widgets",
            "value": "modules"
        },
        {
            "label": I18n.tr("Behavior"),
            "icon": "tune",
            "value": "behavior"
        }
    ]

    readonly property int activeTabIndex: {
        for (let i = 0; i < root.tabOptions.length; ++i) {
            if (root.tabOptions[i].value === root.barTab)
                return i;
        }
        return 0;
    }

    function openSection(section) {
        if (section === "island" || section === "island-clock") {
            root.pendingIslandSection = section === "island-clock" ? "island-clock" : "";
            root.currentSection = "island";
            if (islandLoader.item) {
                if (typeof islandLoader.item.openSection === "function")
                    islandLoader.item.openSection(section);
                else if (typeof islandLoader.item.showOverview === "function")
                    islandLoader.item.showOverview();
                root.pendingIslandSection = "";
            }
        } else {
            root.currentSection = "overview";
        }
    }

    function openWidgetEditor(uid) {
        if (!uid)
            return;
        root.pendingIslandSection = "";
        root.widgetEditorUid = uid;
        root.currentSection = "widget";
    }

    function openSearchPath(path, serial) {
        const section = path.length ? path[0] : "";
        const island = section === "island" || section === "island-clock";
        if (searchRequestSerial !== serial) {
            searchRequestSerial = serial;
            const targetId = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id) : "";
            if (targetId === "bar.appearance.capsules")
                root.barTab = "style";
            else if (targetId.indexOf("bar.modules.") === 0)
                root.barTab = "modules";
            else if (targetId.indexOf("bar.behavior.") === 0)
                root.barTab = "behavior";
            else
                root.barTab = "layout";
            root.currentSection = island ? "island" : "overview";
        }
        if (island !== (root.currentSection === "island"))
            return "cancelled";
        if (!island)
            return "ready";
        if (!(islandLoader.status === Loader.Ready) || !islandLoader.item)
            return "loading";
        return typeof islandLoader.item.openSearchPath === "function" ? islandLoader.item.openSearchPath(section === "island-clock" ? ["island-clock"] : [], serial) : "ready";
    }

    function showOverview() {
        root.pendingIslandSection = "";
        root.currentSection = "overview";
    }

    function handleBack() {
        if (root.currentSection === "island" && islandLoader.item && typeof islandLoader.item.handleBack === "function" && islandLoader.item.handleBack())
            return true;
        if (root.currentSection !== "overview") {
            root.showOverview();
            return true;
        }
        return false;
    }

    function showTab(tab) {
        const target = (tab === "style" || tab === "modules" || tab === "behavior") ? tab : "layout";
        if (root.barTab === target)
            return;
        root.barTab = target;
        barPage.flickable.contentY = barPage.flickable.originY;
    }

    function closeChildWindows() {
        if (islandLoader.item && typeof islandLoader.item.closeChildWindows === "function")
            islandLoader.item.closeChildWindows();
        root.showOverview();
    }

    onCurrentSectionChanged: {
        if (SettingsSearch.searchTarget && !SettingsSearch.applyingSearch && searchRequestSerial === SettingsSearch.searchSerial)
            SettingsSearch.cancelSearch();
        SettingsSearch.retrySearch();
    }

    Connections {
        target: PersonalizationConfig
        function onSelectedBarIdChanged() {
            if (root.currentSection === "widget" && !PersonalizationConfig.barEntryByUid(root.widgetEditorUid))
                root.showOverview();
        }
    }

    BarCapsuleGroupDialog {
        id: capsuleGroupDialog
        widgetCatalog: BarWidgetRegistry
        onMemberEditRequested: uid => root.openWidgetEditor(uid)
    }

    NexusPageBase {
        id: barPage

        anchors.fill: parent
        visible: root.currentSection === "overview"
        showCompactBack: root.showCompactBack
        title: SpotlightCatalog.title("bar")
        onCompactBackRequested: root.compactBackRequested()

        Item {
            id: content

            width: parent.width
            implicitHeight: contentColumn.implicitHeight

            ColumnLayout {
                id: contentColumn

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                width: barPage.cappedWidth
                spacing: M3Tokens.spacing.large

                BarManagerCard {
                    Layout.fillWidth: true
                    Layout.bottomMargin: M3Tokens.spacing.small
                }

                M3.ButtonGroup {
                    id: barTabBar

                    Layout.alignment: Qt.AlignLeft
                    variant: "connected"
                    size: "s"
                    buttonVariant: "tonal"
                    selectionMode: "single"
                    selectionRequired: true
                    model: root.tabOptions
                    selectedIndex: root.activeTabIndex
                    onItemClicked: idx => root.showTab(String(root.tabOptions[idx].value))
                }

                // Single stable layout child keeping all four tabs non-zero width across flips.
                Item {
                    id: tabHost

                    Layout.fillWidth: true
                    implicitHeight: {
                        if (root.barTab === "style")
                            return styleLoader.item ? styleLoader.item.implicitHeight : 0;
                        if (root.barTab === "modules")
                            return modulesLoader.item ? modulesLoader.item.implicitHeight : 0;
                        if (root.barTab === "behavior")
                            return behaviorLoader.item ? behaviorLoader.item.implicitHeight : 0;
                        return layoutSection.implicitHeight;
                    }
                    z: 1

                    BarLayoutSection {
                        id: layoutSection
                        anchors.top: parent.top
                        width: parent.width
                        visible: root.barTab === "layout"
                    }

                    Loader {
                        id: styleLoader
                        anchors.top: parent.top
                        width: parent.width
                        active: root.barTab === "style" || root._styleActivated
                        visible: root.barTab === "style"
                        onLoaded: SettingsSearch.retrySearch()

                        sourceComponent: BarStyleSection {}
                    }

                    Loader {
                        id: modulesLoader
                        anchors.top: parent.top
                        width: parent.width
                        active: root.barTab === "modules" || root._modulesActivated
                        visible: root.barTab === "modules"
                        onLoaded: SettingsSearch.retrySearch()

                        sourceComponent: BarModulesSection {
                            onIslandRequested: root.openSection("island")
                            onWidgetEditorRequested: entryUid => root.openWidgetEditor(entryUid)
                            onGroupEditorRequested: groupUid => capsuleGroupDialog.openGroup(groupUid)
                        }
                    }

                    Loader {
                        id: behaviorLoader
                        anchors.top: parent.top
                        width: parent.width
                        active: root.barTab === "behavior" || root._behaviorActivated
                        visible: root.barTab === "behavior"
                        onLoaded: SettingsSearch.retrySearch()

                        sourceComponent: BarBehaviorSection {}
                    }
                }
            }
        }
    }

    Loader {
        id: islandLoader

        onLoaded: {
            SettingsSearch.retrySearch();
            if (item && "parentModal" in item)
                item.parentModal = Qt.binding(() => root.parentModal);
            if (item && "presentationActive" in item)
                item.presentationActive = Qt.binding(() => root.presentationActive && root.currentSection === "island");
            if (root.pendingIslandSection !== "" && item && typeof item.openSection === "function")
                item.openSection(root.pendingIslandSection);
            root.pendingIslandSection = "";
        }

        anchors.fill: parent
        active: root.currentSection === "island"
        visible: root.currentSection === "island"
        source: {
            const route = SpotlightCatalog.route("bar.island");
            return root.currentSection === "island" && route && route.sourceUrl ? route.sourceUrl : "";
        }
    }

    Loader {
        id: widgetEditorLoader

        anchors.fill: parent
        active: root.currentSection === "widget"
        visible: active

        sourceComponent: BarWidgetPage {
            widgetUid: root.widgetEditorUid
            onBackRequested: root.showOverview()
            onRouteRequested: section => root.openSection(section)
            onGroupEditRequested: groupUid => capsuleGroupDialog.openGroup(groupUid)
        }
    }
}
