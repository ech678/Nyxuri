pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import "../components"

// Settings modal dialog for inspecting & customizing a capsuleGroup.
MaterialDialog {
    id: root

    property string groupUid: ""
    property var widgetCatalog: null

    signal memberEditRequested(string uid)

    function openGroup(uid) {
        root.groupUid = String(uid || "");
        if (root.groupUid)
            root.open();
    }

    implicitWidth: 500
    dialogTitle: {
        const entry = PersonalizationConfig.barEntryByUid(root.groupUid);
        const name = entry && entry.overrides && entry.overrides.name ? String(entry.overrides.name) : "";
        return name || I18n.tr("Capsule group");
    }

    BarWidgetPickerPopup {
        id: memberPicker
        targetZone: "left"
        onWidgetSelected: (widgetId, _zone) => {
            if (widgetId !== "capsuleGroup" && widgetId !== "island")
                PersonalizationConfig.addBarEntryToGroup(root.groupUid, widgetId, -1);
            memberPicker.close();
        }
    }

    contentComponent: Item {
        implicitWidth: 452
        implicitHeight: Math.min(480, Math.max(180, flick.contentHeight))

        Flickable {
            id: flick
            anchors.fill: parent
            contentWidth: width
            contentHeight: groupEditor.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            BarCapsuleGroupEditor {
                id: groupEditor
                width: flick.width
                groupUid: root.groupUid
                widgetCatalog: root.widgetCatalog
                onMemberEditRequested: uid => {
                    root.close();
                    root.memberEditRequested(uid);
                }
                onUngrouped: root.close()
                onAddMemberRequested: memberPicker.open()
            }
        }
    }

    actionsComponent: RowLayout {
        DialogButton {
            text: I18n.tr("Done")
            onClicked: root.close()
        }
    }
}
