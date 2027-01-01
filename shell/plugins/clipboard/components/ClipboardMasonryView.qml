pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import qs.ui.containers

// Deterministic shortest-column staggered masonry view with 2D spatial keyboard navigation.
Item {
    id: root

    property var entries: []
    property int currentIndex: -1
    property bool hoverEnabled: true
    property bool altHeld: false
    property bool actionRunning: false
    property string actionEntryId: ""
    property string actionState: "idle"
    property bool canPaste: true

    property var _layoutPositions: []
    property real _totalContentHeight: 0
    property int _columnCount: 3
    property int _displayCap: 120
    readonly property real viewportMaskRadius: M3Tokens.shape.largeIncreased
    readonly property real bottomSpacer: M3Tokens.shape.largeIncreased + M3Tokens.spacing.small
    readonly property int edgeInset: 6
    property real _lastPointerX: -1
    property real _lastPointerY: -1

    signal currentIndexChangedRequested(int idx)
    signal pasteRequested(int idx)
    signal copyRequested(int idx)
    signal pinRequested(int idx)
    signal deleteRequested(int idx)
    signal previewRequested(int idx)
    signal contextMenuRequested(int idx, real sceneX, real sceneY)
    signal pointerMoved

    readonly property var visibleEntries: {
        const list = Array.isArray(entries) ? entries : [];
        return list.slice(0, _displayCap);
    }

    function cardHeightFor(entry, colWidth): real {
        if (!entry)
            return 100;
        const kind = String(entry.payloadKind || "text");
        const subtype = String(entry.textSubtype || "plain");
        if (kind === "image") {
            const w = Number(entry.width || 0);
            const h = Number(entry.height || 0);
            if (w > 0 && h > 0)
                return Math.max(120, Math.min(224, Math.round(colWidth * (h / w))));
            return 156;
        }
        if (entry.colorHex && String(entry.colorHex) !== "")
            return 112;
        if (kind === "file" || kind === "file-list") {
            const count = Math.max(1, Number(entry.fileCount || 1));
            return Math.max(96, Math.min(168, 76 + Math.min(4, count) * 20));
        }
        if (subtype === "link") {
            const len = String(entry.preview || "").trim().length;
            return len > 56 ? 124 : 104;
        }
        const raw = String(entry.preview || "").trim();
        const explicitLines = raw === "" ? 1 : raw.split("\n").length;
        const charsPerLine = Math.max(18, Math.floor((colWidth - 24) / 7.5));
        const wrappedEst = Math.max(explicitLines, Math.ceil(Math.min(raw.length, 240) / charsPerLine));
        const clampedLines = Math.max(1, Math.min(6, wrappedEst));
        if (subtype === "code")
            return Math.max(108, Math.min(192, 68 + clampedLines * 19));
        return Math.max(92, Math.min(180, 68 + clampedLines * 18));
    }

    function recomputeLayout(): void {
        const inset = root.edgeInset;
        const gap = M3Tokens.spacing.medium;
        const availW = Math.max(320, flickable.width - inset * 2 - M3Tokens.padding.small);
        const cols = availW >= 680 ? 3 : 2;
        const colW = Math.floor((availW - gap * (cols - 1)) / cols);
        const colHeights = [];
        for (let c = 0; c < cols; c++)
            colHeights.push(0);

        const list = root.visibleEntries;
        const positions = [];
        for (let i = 0; i < list.length; i++) {
            let bestCol = 0;
            for (let c = 1; c < cols; c++) {
                if (colHeights[c] < colHeights[bestCol])
                    bestCol = c;
            }
            const h = root.cardHeightFor(list[i], colW);
            const x = inset + bestCol * (colW + gap);
            const y = inset + colHeights[bestCol];
            positions.push({
                index: i,
                col: bestCol,
                x: x,
                y: y,
                w: colW,
                h: h
            });
            colHeights[bestCol] += h + gap;
        }

        let maxH = 0;
        for (let c = 0; c < cols; c++) {
            if (colHeights[c] > maxH)
                maxH = colHeights[c];
        }
        root._columnCount = cols;
        root._layoutPositions = positions;
        root._totalContentHeight = Math.max(0, maxH + inset * 2);
    }

    function resetScroll(): void {
        flickable.contentY = 0;
    }

    function resetView(): void {
        _displayCap = 120;
        recomputeLayout();
    }

    function ensureIndexAvailable(idx: int): void {
        if (idx < _displayCap)
            return;
        _displayCap = Math.ceil((idx + 1) / 120) * 120;
        recomputeLayout();
    }

    function ensureCurrentVisible(): void {
        const idx = root.currentIndex;
        if (idx < 0 || idx >= root._layoutPositions.length)
            return;
        const pos = root._layoutPositions[idx];
        const pad = root.edgeInset + M3Tokens.padding.extraSmall;
        const top = pos.y - pad;
        const bottom = pos.y + pos.h + pad;
        const viewTop = flickable.contentY;
        const viewBottom = flickable.contentY + flickable.height;
        if (top < viewTop) {
            flickable.contentY = Math.max(0, top);
        } else if (bottom > viewBottom) {
            const maxY = Math.max(0, flickable.contentHeight - flickable.height);
            flickable.contentY = Math.min(maxY, bottom - flickable.height);
        }
    }

    function moveVertical(delta: int): int {
        const positions = root._layoutPositions;
        const count = positions.length;
        if (count === 0)
            return -1;
        if (root.currentIndex < 0 || root.currentIndex >= count)
            return root.currentIndex < 0 ? 0 : count - 1;
        const cur = positions[root.currentIndex];
        const sameCol = positions.filter(p => p.col === cur.col);
        const posInCol = sameCol.findIndex(p => p.index === cur.index);
        const nextPosInCol = posInCol + delta;
        if (nextPosInCol >= 0 && nextPosInCol < sameCol.length)
            return sameCol[nextPosInCol].index;
        // Fallback linear wrap across edge
        return Math.max(0, Math.min(count - 1, root.currentIndex + delta));
    }

    function moveHorizontal(delta: int): int {
        const positions = root._layoutPositions;
        const count = positions.length;
        if (count === 0)
            return -1;
        if (root.currentIndex < 0 || root.currentIndex >= count)
            return 0;
        const cur = positions[root.currentIndex];
        const targetCol = cur.col + delta;
        if (targetCol < 0 || targetCol >= root._columnCount)
            return root.currentIndex;
        const curMidY = cur.y + cur.h / 2;
        let bestIdx = root.currentIndex;
        let bestDist = 1e9;
        for (let i = 0; i < positions.length; i++) {
            const p = positions[i];
            if (p.col !== targetCol)
                continue;
            const dist = Math.abs((p.y + p.h / 2) - curMidY);
            if (dist < bestDist) {
                bestDist = dist;
                bestIdx = p.index;
            }
        }
        return bestIdx;
    }

    onEntriesChanged: {
        Qt.callLater(() => root.recomputeLayout());
    }
    onVisibleEntriesChanged: recomputeLayout()
    onCurrentIndexChanged: ensureCurrentVisible()
    onWidthChanged: recomputeLayout()

    Flickable {
        id: flickable
        anchors.fill: parent
        clip: true
        readonly property real maskRadius: Math.min(root.viewportMaskRadius, width / 2, height / 2)
        layer.enabled: root.visible && flickable.maskRadius > 0
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: flickable.width
                height: flickable.height
                color: "white"
                antialiasing: true
                topLeftRadius: flickable.maskRadius
                topRightRadius: flickable.maskRadius
                bottomLeftRadius: flickable.maskRadius
                bottomRightRadius: flickable.maskRadius
            }
        }
        contentWidth: width
        contentHeight: root._totalContentHeight + (showMoreBtn.visible ? showMoreBtn.height + M3Tokens.spacing.medium : 0) + root.bottomSpacer
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: StyledScrollBar {}
        WheelScrollController {
            flickable: flickable
        }

        Behavior on contentY {
            M3.SpatialAnim {
                speed: M3Motion.fast
                schemeOverride: "standard"
            }
        }

        Item {
            id: canvas
            width: flickable.width
            height: root._totalContentHeight

            Repeater {
                model: root.visibleEntries

                delegate: ClipboardNoteCard {
                    required property var modelData
                    required property int index

                    readonly property var pos: index < root._layoutPositions.length ? root._layoutPositions[index] : ({
                            x: 0,
                            y: 0,
                            w: 220,
                            h: 120
                        })

                    x: pos.x
                    y: pos.y
                    width: pos.w
                    height: pos.h

                    entry: modelData
                    cardIndex: index
                    selected: index === root.currentIndex
                    quickIndex: index + 1
                    altHeld: root.altHeld
                    hoverEnabled: root.hoverEnabled
                    actionRunning: root.actionRunning
                    actionForThis: root.actionEntryId !== "" && root.actionEntryId === String(modelData?.id || "")
                    actionState: root.actionState
                    canPaste: root.canPaste

                    onHoveredIndex: idx => {
                        if (root.hoverEnabled)
                            root.currentIndexChangedRequested(idx);
                    }
                    onClicked: root.currentIndexChangedRequested(index)
                    onDoubleClicked: {
                        root.currentIndexChangedRequested(index);
                        root.pasteRequested(index);
                    }
                    onPasteClicked: {
                        root.currentIndexChangedRequested(index);
                        root.pasteRequested(index);
                    }
                    onCopyClicked: {
                        root.currentIndexChangedRequested(index);
                        root.copyRequested(index);
                    }
                    onPinClicked: {
                        root.currentIndexChangedRequested(index);
                        root.pinRequested(index);
                    }
                    onDeleteClicked: root.deleteRequested(index)
                    onContextMenuRequested: (sx, sy) => {
                        root.currentIndexChangedRequested(index);
                        root.contextMenuRequested(index, sx, sy);
                    }
                }
            }
        }

        M3.Button {
            id: showMoreBtn
            anchors.horizontalCenter: parent.horizontalCenter
            y: root._totalContentHeight + M3Tokens.spacing.small
            visible: Array.isArray(root.entries) && root.entries.length > root._displayCap
            size: "s"
            variant: "tonal"
            icon: "expand_more"
            text: I18n.tr("Show more (%1)").arg(Math.max(0, (root.entries ? root.entries.length : 0) - root._displayCap))
            onClicked: {
                root._displayCap += 120;
                root.recomputeLayout();
            }
        }
    }

    // PointerMoveGate: unlock hover only when pointer coordinates actually move (never blocks child hover/clicks)
    HoverHandler {
        id: pointerGate
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onPointChanged: {
            const p = point.position;
            if (Math.abs(p.x - root._lastPointerX) > 1.5 || Math.abs(p.y - root._lastPointerY) > 1.5) {
                root._lastPointerX = p.x;
                root._lastPointerY = p.y;
                root.pointerMoved();
            }
        }
    }
}
