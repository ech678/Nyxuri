pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.shell
import qs.services.system
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.preferences

// Sidebars page (M3 Expressive × Noctalia density): 3 orthogonal sub-tabs:
// Sidebars (includes relocated Hot corners) | Desktop Cards | Clock & Monitor.
// Zero legacy imports, zero NexusStyle, consumer leases active only on view.
NexusPageBase {
    id: root

    title: SpotlightCatalog.title("sidebar")

    readonly property Item searchLeaf: root.flickable

    property var parentModal: null
    property bool presentationActive: false
    property string activeTab: "sidebars"

    readonly property var tabOptions: [
        {
            "label": I18n.tr("Sidebars"),
            "icon": "side_navigation",
            "value": "sidebars"
        },
        {
            "label": I18n.tr("Desktop Cards"),
            "icon": "widgets",
            "value": "cards"
        },
        {
            "label": I18n.tr("Clock & Monitor"),
            "icon": "schedule",
            "value": "clock"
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
        const valid = tab === "cards" || tab === "clock" ? tab : "sidebars";
        if (root.activeTab === valid)
            return;
        root.activeTab = valid;
        root.flickable.contentY = root.flickable.originY;
    }

    function tabForAnchor(anchorId) {
        if (anchorId === "sidebar.section.desktop-card-layout" || anchorId === "sidebar.section.system-cards")
            return "cards";
        if (anchorId === "sidebar.section.clock-style")
            return "clock";
        return "sidebars";
    }

    function syncTabFromSearch() {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        if (id.indexOf("sidebar.section.") === 0 || id === "account.section.hot-corners")
            root.showTab(root.tabForAnchor(id));
    }

    function openSearchPath(path, serial) {
        const id = SettingsSearch.searchTarget ? String(SettingsSearch.searchTarget.id || "") : "";
        root.showTab(root.tabForAnchor(id));
        return "ready";
    }

    onPresentationActiveChanged: SystemMonitorService.setConsumerModules("general-sidebar-settings", root.presentationActive ? ["gpu", "disk"] : [])
    Component.onCompleted: {
        root.syncTabFromSearch();
        SystemMonitorService.setConsumerModules("general-sidebar-settings", root.presentationActive ? ["gpu", "disk"] : []);
    }
    Component.onDestruction: SystemMonitorService.clearConsumer("general-sidebar-settings")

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

        ColumnLayout {
            id: pageColumn

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: root.cappedWidth
            spacing: M3Tokens.spacing.medium

            M3.ButtonGroup {
                id: sidebarTabBar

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

            Loader {
                id: sidebarsTabLoader
                Layout.fillWidth: true
                active: root.activeTab === "sidebars"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: SidebarAppearanceSection {
                    width: sidebarsTabLoader.width
                }
            }

            Loader {
                id: cardsTabLoader
                Layout.fillWidth: true
                active: root.activeTab === "cards"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: SidebarDesktopCardsSection {
                    width: cardsTabLoader.width
                }
            }

            Loader {
                id: clockTabLoader
                Layout.fillWidth: true
                active: root.activeTab === "clock"
                visible: active
                asynchronous: true
                onLoaded: SettingsSearch.retrySearch()
                sourceComponent: SidebarClockMonitorSection {
                    width: clockTabLoader.width
                }
            }
        }
    }
}
