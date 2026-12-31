pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.services.bar
import qs.ui
import qs.ui.m3 as M3
import qs.ui.preferences
import qs.ui.containers

// Live-search widget picker dialog (Noctalia WidgetAddPopup pattern on pure M3E):
// auto-focuses the outlined search field, filters as you type, guards the
// cross-bar island singleton and vertical-bar compatibility.
MaterialDialog {
    id: root

    property string targetZone: "left"
    property string searchQuery: ""
    readonly property bool islandTaken: PersonalizationConfig.anyBarUsesWidget("island")
    readonly property bool barVertical: PersonalizationConfig.barAxes.position === "left" || PersonalizationConfig.barAxes.position === "right"
    readonly property var filteredOptions: {
        const q = root.searchQuery.trim().toLowerCase();
        const opts = BarWidgetRegistry.options();
        if (q === "")
            return opts;
        return opts.filter(opt => String(opt.label || "").toLowerCase().includes(q) || String(opt.value || "").toLowerCase().includes(q));
    }

    signal widgetSelected(string widgetId, string targetZone)

    dialogTitle: I18n.tr("Add widget")
    implicitWidth: M3Tokens.dp(440)

    onOpened: root.searchQuery = ""

    contentComponent: Item {
        id: pickerBody

        implicitWidth: M3Tokens.dp(384)
        implicitHeight: Math.min(M3Tokens.dp(440), M3Tokens.dp(8) + searchField.implicitHeight + M3Tokens.spacing.small + Math.max(M3Tokens.dp(120), flick.contentHeight))

        Component.onCompleted: Qt.callLater(() => searchField.focusInput())

        M3.TextField {
            id: searchField

            anchors.top: parent.top
            anchors.topMargin: M3Tokens.dp(8)
            anchors.left: parent.left
            anchors.right: parent.right
            variant: "outlined"
            label: I18n.tr("Search widgets")
            placeholderText: I18n.tr("Filter by name or id...")
            leadingIcon: "search"
            trailingIcon: root.searchQuery.length > 0 ? "close" : ""
            trailingClickable: true
            text: root.searchQuery
            onTextEdited: edited => root.searchQuery = String(edited || "")
            onTrailingClicked: {
                root.searchQuery = "";
                searchField.clear();
                searchField.focusInput();
            }
        }

        Flickable {
            id: flick

            anchors.top: searchField.bottom
            anchors.topMargin: M3Tokens.spacing.small
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            contentWidth: width
            contentHeight: listCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: listCol

                width: flick.width
                spacing: M3Tokens.dp(2)

                PreferenceGroup {
                    visible: root.filteredOptions.length > 0

                    Repeater {
                        model: root.filteredOptions

                        PreferenceAction {
                            required property var modelData

                            readonly property bool blockedSingleton: modelData.value === "island" && root.islandTaken
                            readonly property bool blockedOrientation: root.barVertical && !BarWidgetRegistry.supportsVertical(modelData.value)
                            readonly property bool blocked: blockedSingleton || blockedOrientation

                            icon: modelData.icon || "widgets"
                            text: modelData.label
                            subtext: blockedSingleton
                                ? I18n.tr("Already placed on a bar")
                                : blockedOrientation
                                    ? I18n.tr("Not available on a vertical bar")
                                    : String(modelData.value || "")
                            trailingIcon: blocked ? "block" : "add"
                            enabled: !blocked
                            onClicked: {
                                root.widgetSelected(modelData.value, root.targetZone);
                                root.close();
                            }
                        }
                    }
                }

                M3.Label {
                    visible: root.filteredOptions.length === 0
                    Layout.fillWidth: true
                    Layout.topMargin: M3Tokens.padding.large
                    Layout.bottomMargin: M3Tokens.padding.large
                    horizontalAlignment: Text.AlignHCenter
                    role: "bodyMedium"
                    color: M3Tokens.color.m3onSurfaceVariant
                    text: I18n.tr("No widgets match “%1”").arg(root.searchQuery.trim())
                }
            }
        }
    }

    actionsComponent: RowLayout {
        Layout.fillWidth: true

        Item {
            Layout.fillWidth: true
        }

        M3.Button {
            size: "s"
            variant: "tonal"
            text: I18n.tr("Close")
            onClicked: root.close()
        }
    }
}
