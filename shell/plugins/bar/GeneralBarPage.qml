pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n

// Bar & Island settings plugin root.
// Clean 3-tab surface: Appearance | Modules | Behavior (plus Island & per-widget subpages).
Item {
    id: root

    readonly property bool rendersPageTitle: true
    property int searchRequestSerial: -1
    readonly property var searchLeaf: currentSection === "overview" ? barPage.flickable : islandLoader.item ? (islandLoader.item.searchLeaf || islandLoader.item) : root
    property var parentModal: null
    property bool presentationActive: false

    property string currentSection: "overview"
    property string barTab: "appearance"
    property bool _modulesActivated: false
    property bool _behaviorActivated: false

    onBarTabChanged: {
        if (root.barTab === "modules")
            root._modulesActivated = true;
        else if (root.barTab === "behavior")
            root._behaviorActivated = true;
    }

    property string widgetEditorUid: ""
    property string pendingIslandSection: ""

    function openSection(section) {
        if (section === "island" || section === "island-clock") {
            root.pendingIslandSection = section === "island-clock" ? "island-clock" : "";
            root.currentSection = "island";
            if (islandLoader.item) {
                if (section === "island-clock" && typeof islandLoader.item.openClockStyle === "function")
                    islandLoader.item.openClockStyle();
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
            if (targetId.indexOf("bar.modules.") === 0)
                root.barTab = "modules";
            else if (targetId.indexOf("bar.behavior.") === 0)
                root.barTab = "behavior";
            else
                root.barTab = "appearance";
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

    function showTab(tab) {
        const target = (tab === "modules" || tab === "behavior") ? tab : "appearance";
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

    BarWidgetCatalog {
        id: sharedCatalog
    }

    BarCapsuleGroupDialog {
        id: capsuleGroupDialog
        widgetCatalog: sharedCatalog
        onMemberEditRequested: uid => root.openWidgetEditor(uid)
    }

    NexusPageBase {
        id: barPage

        anchors.fill: parent
        visible: root.currentSection === "overview"
        title: SpotlightCatalog.title("bar")

        Item {
            id: content

            width: parent.width
            implicitHeight: contentColumn.implicitHeight

            ColumnLayout {
                id: contentColumn

                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                width: barPage.cappedWidth
                spacing: 0

                BarManagerCard {
                    Layout.fillWidth: true
                    Layout.bottomMargin: NexusStyle.padding.small
                }

                StyledButtonGroup {
                    Layout.alignment: Qt.AlignLeft
                    Layout.bottomMargin: NexusStyle.padding.small
                    model: [
                        {
                            "label": I18n.tr("Appearance"),
                            "value": "appearance"
                        },
                        {
                            "label": I18n.tr("Modules"),
                            "value": "modules"
                        },
                        {
                            "label": I18n.tr("Behavior"),
                            "value": "behavior"
                        }
                    ]
                    currentValue: root.barTab
                    buttonHeight: 36
                    horizontalPadding: 16
                    textPixelSize: NexusStyle.font.bodyMedium
                    onValueSelected: value => root.showTab(String(value))
                }

                // Single stable layout child keeping all three tabs non-zero width across flips.
                Item {
                    id: tabHost

                    Layout.fillWidth: true
                    implicitHeight: {
                        if (root.barTab === "modules")
                            return modulesLoader.item ? modulesLoader.item.implicitHeight : 0;
                        if (root.barTab === "behavior")
                            return behaviorLoader.item ? behaviorLoader.item.implicitHeight : 0;
                        return appearanceSection.implicitHeight;
                    }
                    z: 1

                    BarAppearanceSection {
                        id: appearanceSection
                        anchors.top: parent.top
                        width: parent.width
                        visible: root.barTab === "appearance"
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
            if (root.pendingIslandSection === "island-clock" && item && typeof item.openClockStyle === "function")
                item.openClockStyle();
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
