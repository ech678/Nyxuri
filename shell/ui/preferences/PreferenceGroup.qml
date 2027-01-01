pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui

// M3 Expressive segmented card-group container: stacks Preference* rows with
// a 2dp gap and dynamically maintains `first` / `last` on visible children so
// conditional rows always keep outer largeIncreased rounding intact.
// Connects child visibleChanged signals directly (zero Instantiator/Connections overhead).
ColumnLayout {
    id: root

    property bool connectTop: true
    property bool _syncQueued: false
    property var _boundRows: []

    function _scheduleSync(): void {
        if (root._syncQueued)
            return;
        root._syncQueued = true;
        Qt.callLater(() => {
            root._syncQueued = false;
            root.syncEdges();
        });
    }

    function _rebindChildren(): void {
        const nextBound = [];
        const prev = root._boundRows;
        for (let i = 0; i < children.length; i += 1) {
            const child = children[i];
            if (!child || child.isPreferenceRow !== true)
                continue;
            if (prev.indexOf(child) < 0)
                child.visibleChanged.connect(root._scheduleSync);
            nextBound.push(child);
        }
        for (let i = 0; i < prev.length; i += 1) {
            const old = prev[i];
            if (old && nextBound.indexOf(old) < 0) {
                try {
                    old.visibleChanged.disconnect(root._scheduleSync);
                } catch (_err) {
                    // Signal may already be disconnected during child teardown.
                    void _err;
                }
            }
        }
        root._boundRows = nextBound;
    }

    function syncEdges(): void {
        root._rebindChildren();
        const visibleRows = [];
        for (let i = 0; i < root._boundRows.length; i += 1) {
            const child = root._boundRows[i];
            if (child && child.visible)
                visibleRows.push(child);
        }
        for (let i = 0; i < visibleRows.length; i += 1) {
            visibleRows[i].first = (i === 0) && root.connectTop;
            visibleRows[i].last = (i === visibleRows.length - 1);
        }
    }

    Layout.fillWidth: true
    spacing: M3Tokens.dp(2)

    onChildrenChanged: root._scheduleSync()
    onConnectTopChanged: root._scheduleSync()
    Component.onCompleted: root.syncEdges()
    Component.onDestruction: {
        const prev = root._boundRows;
        root._boundRows = [];
        for (let i = 0; i < prev.length; i += 1) {
            if (prev[i]) {
                try {
                    prev[i].visibleChanged.disconnect(root._scheduleSync);
                } catch (_err) {
                    // Signal may already be disconnected during child teardown.
                    void _err;
                }
            }
        }
    }
}
