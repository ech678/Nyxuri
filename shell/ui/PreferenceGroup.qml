import QtQuick
import QtQml.Models
import QtQuick.Layouts
import qs.commons
import qs.ui

// M3 Expressive segmented card-group container: stacks Preference* rows with
// a 2dp gap and dynamically maintains `first` / `last` on visible children so
// conditional rows always keep outer largeIncreased rounding intact.
ColumnLayout {
    id: root

    property bool connectTop: true

    function syncEdges(): void {
        const visibleRows = [];
        for (let i = 0; i < children.length; i += 1) {
            const child = children[i];
            if (child && child.isPreferenceRow === true && child.visible)
                visibleRows.push(child);
        }
        for (let i = 0; i < visibleRows.length; i += 1) {
            visibleRows[i].first = (i === 0) && root.connectTop;
            visibleRows[i].last = (i === visibleRows.length - 1);
        }
    }

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    onChildrenChanged: Qt.callLater(root.syncEdges)
    onConnectTopChanged: Qt.callLater(root.syncEdges)
    Component.onCompleted: root.syncEdges()

    Instantiator {
        model: root.children.length
        delegate: Connections {
            required property int index
            target: index >= 0 && index < root.children.length && root.children[index] && root.children[index].isPreferenceRow === true ? root.children[index] : null
            function onVisibleChanged(): void {
                root.syncEdges();
            }
        }

        Component.onCompleted: root.syncEdges()
    }
}
