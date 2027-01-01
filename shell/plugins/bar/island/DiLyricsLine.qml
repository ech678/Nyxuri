import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

// Fork & Trim: dux-shell quickshell/Modules/DBar/Widgets/MediaLyricLine.qml
// Crisp integer-pixel lyric viewport with:
//   - Balanced word-boundary pagination (eliminates 2-word trailing stubs)
//   - Active-page width reporting (currentPageWidth) so the pill hugs visible text
//   - Dual-slot vertical slide + crossfade transitions
//   - Event-driven KRC word-by-word karaoke fill (zero polling loops)
Item {
    id: root

    property string text: ""
    property var words: []
    property real lineTimeMs: 0
    property real lineDurationMs: 4000
    property real positionMs: 0
    property bool playing: false
    property bool karaokeEnabled: true
    property bool animationsEnabled: Appearance.animationsEnabled
    property real maxPageWidth: 320
    property int horizontalAlignment: Text.AlignLeft

    property int fontPixelSize: M3Tokens.type.baseline.bodySmall.size
    property string fontFamily: Fonts.ui
    property int fontWeight: Font.DemiBold
    property color color: Appearance.colors.colOnLayer0
    property color dimColor: ColorUtils.applyAlpha(root.color, 0.44)
    property int fixedLineHeight: 0

    readonly property int textHeight: root.fixedLineHeight > 0 ? root.fixedLineHeight : Math.ceil(measure.implicitHeight)
    readonly property int naturalWidth: Math.ceil(fullMeasure.implicitWidth)
    readonly property int currentPageWidth: currentFace.text.length > 0 ? Math.ceil(pageMeasure.implicitWidth) : naturalWidth

    property string _pagedKey: ""
    property string _pageKey: ""
    property var _pages: []
    property var _wordMetrics: ({})
    property var _pageWidths: ({})
    property bool _snapping: false
    property real _shift: 0
    property double _syncWallMs: Date.now()

    implicitWidth: root.currentPageWidth
    implicitHeight: Math.max(root.fontPixelSize + 1, root.textHeight)
    clip: true

    readonly property string _fontKey: root.fontFamily + "/" + root.fontPixelSize + "/" + root.fontWeight
    readonly property string _lineKey: root.text + "|" + root.lineTimeMs + "|" + (Array.isArray(root.words) ? root.words.length : 0)

    on_LineKeyChanged: place()
    onMaxPageWidthChanged: place()
    on_FontKeyChanged: place()
    onPlayingChanged: {
        if (root.playing)
            root._syncWallMs = Date.now();
        place();
    }
    onKaraokeEnabledChanged: place()
    onVisibleChanged: {
        if (!visible) {
            stopAnimations();
        } else {
            root._syncWallMs = Date.now();
            place();
        }
    }
    Component.onCompleted: {
        root._syncWallMs = Date.now();
        place();
    }
    Component.onDestruction: stopAnimations()

    function syncPosition(nextPosMs): void {
        root.positionMs = nextPosMs;
        root._syncWallMs = Date.now();
        place();
    }

    function stopAnimations(): void {
        nextCueTimer.stop();
        sweepMotion.stop();
        slideAnim.stop();
    }

    function widthOf(str): real {
        measure.text = String(str || "").replace(/\s+$/, "");
        return measure.implicitWidth;
    }

    function tokenizeForPaging(rawChunks): var {
        const tokens = [];
        for (let i = 0; i < rawChunks.length; i += 1) {
            const chunk = String(rawChunks[i] || "").replace(/\s*\n\s*/g, " ");
            if (chunk.length === 0)
                continue;
            const open = tokens.length > 0 && !tokens[tokens.length - 1].closed;
            const isCjk = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(chunk);
            if (open && !isCjk) {
                tokens[tokens.length - 1].last = i;
                tokens[tokens.length - 1].text += chunk;
            } else {
                tokens.push({
                    first: i,
                    last: i,
                    text: chunk,
                    closed: /\s$/.test(chunk) || isCjk
                });
            }
            tokens[tokens.length - 1].closed = /\s$/.test(chunk) || isCjk;
        }
        return tokens;
    }

    // Balanced pagination: if a line exceeds maxW, divide into ~equal chunks
    // so long lines split cleanly in half instead of stranding 1-2 words at the end.
    function paginate(rawChunks, maxW): var {
        const cap = Math.max(60, maxW);
        const tokens = tokenizeForPaging(rawChunks);
        const fullW = fullMeasure.implicitWidth;
        const pageCount = fullW > cap ? Math.max(2, Math.ceil(fullW / cap)) : 1;
        const balancedCap = pageCount > 1 ? Math.min(cap, Math.max(60, Math.ceil(fullW / pageCount) + 18)) : cap;

        const result = [];
        let page = null;
        for (let i = 0; i < tokens.length; i += 1) {
            const tok = tokens[i];
            if (page && widthOf(page.text + tok.text) > balancedCap) {
                // Only exceed balancedCap on the final allowed page if it still fits within hard cap,
                // preventing an extra tiny orphan page.
                if (result.length + 1 >= pageCount && widthOf(page.text + tok.text) <= cap) {
                    page.last = tok.last;
                    page.text += tok.text;
                    continue;
                }
                result.push(page);
                page = null;
            }
            if (!page) {
                page = {
                    first: tok.first,
                    last: tok.last,
                    text: tok.text
                };
                continue;
            }
            page.last = tok.last;
            page.text += tok.text;
        }
        if (page)
            result.push(page);
        if (result.length === 0)
            result.push({
                first: 0,
                last: 0,
                text: ""
            });
        return result;
    }

    function plainChunks(lineText, maxW): var {
        const clean = String(lineText || "").replace(/\s*\n\s*/g, " ").trim();
        if (clean.length === 0)
            return [];
        if (/\s/.test(clean)) {
            const spaced = clean.match(/\S+\s*/g);
            if (spaced && spaced.length > 0) {
                const out = [];
                for (let i = 0; i < spaced.length; i += 1) {
                    if (widthOf(spaced[i]) > Math.max(60, maxW)) {
                        for (let c = 0; c < spaced[i].length; c += 1)
                            out.push(spaced[i][c]);
                    } else {
                        out.push(spaced[i]);
                    }
                }
                return out;
            }
        }
        const chars = [];
        for (let i = 0; i < clean.length; i += 1)
            chars.push(clean[i]);
        return chars;
    }

    function place(): void {
        nextCueTimer.stop();
        sweepMotion.stop();

        if (!root.visible || root.maxPageWidth <= 0 || root.text.trim().length === 0) {
            if (root.text.trim().length === 0)
                clearLine();
            return;
        }

        const hasWords = Array.isArray(root.words) && root.words.length > 0;
        const budget = Math.max(60, Math.round(root.maxPageWidth));
        const pagedSig = root._lineKey + "/" + budget + "/" + root._fontKey;
        if (pagedSig !== root._pagedKey) {
            root._pagedKey = pagedSig;
            const chunks = hasWords ? root.words.map(w => String(w.text || "")) : plainChunks(root.text, budget);
            root._pages = paginate(chunks, budget);
            root._wordMetrics = ({});
            root._pageWidths = ({});
        }

        const livePosMs = root.playing ? (root.positionMs + Math.max(0, Date.now() - root._syncWallMs)) : root.positionMs;
        const relMs = Math.max(0, livePosMs - root.lineTimeMs);
        if (hasWords && root.karaokeEnabled) {
            placeWords(relMs);
        } else {
            placeLine(relMs);
        }
    }

    function placeWords(relMs): void {
        const list = root.words;
        let idx = -1;
        for (let i = 0; i < list.length; i += 1) {
            if (list[i].offsetMs <= relMs)
                idx = i;
        }
        const page = root._pages.find(p => idx <= p.last) ?? root._pages[root._pages.length - 1];
        const pageId = root._lineKey + "/" + page.first;

        if (idx < page.first) {
            turnTo(pageId, page.text, 0, false);
            if (root.playing) {
                const firstWord = list[page.first];
                const waitMs = Math.max(16, (firstWord ? firstWord.offsetMs : 0) - relMs);
                nextCueTimer.interval = Math.min(60000, waitMs);
                nextCueTimer.start();
            }
            return;
        }

        const metrics = wordPageMetrics(page);
        const offset = idx - page.first;
        const beforePx = metrics[offset] ?? 0;
        const targetPx = Math.min(root.maxPageWidth, metrics[offset + 1] ?? 0);

        const word = list[idx];
        const wordStart = Number(word.offsetMs) || 0;
        const wordDur = Math.max(1, Number(word.durationMs) || 1);
        const wordEnd = wordStart + wordDur;
        const progress = Math.max(0, Math.min(1, (relMs - wordStart) / wordDur));
        const currentPx = beforePx + (targetPx - beforePx) * progress;

        turnTo(pageId, page.text, currentPx, true);

        if (!root.playing)
            return;

        if (relMs < wordEnd) {
            sweepMotion.to = targetPx;
            sweepMotion.duration = Math.max(16, Math.min(30000, wordEnd - relMs));
            sweepMotion.start();
        }

        const nextWord = idx + 1 < list.length ? list[idx + 1] : null;
        let wakeAt = nextWord ? nextWord.offsetMs : wordEnd;
        if (wakeAt <= relMs)
            wakeAt = wordEnd > relMs ? wordEnd : relMs + 120;
        if (nextWord || relMs < wordEnd) {
            nextCueTimer.interval = Math.max(16, Math.min(30000, wakeAt - relMs));
            nextCueTimer.start();
        }
    }

    function placeLine(relMs): void {
        const pages = root._pages;
        const span = Math.max(400, root.lineDurationMs);
        const timed = pages.length > 1;
        const pageIndex = timed ? Math.max(0, Math.min(pages.length - 1, Math.floor(relMs / span * pages.length))) : 0;
        const page = pages[pageIndex];
        const pageId = root._lineKey + "/" + page.first;
        let pageWidth = root._pageWidths[pageId];
        if (pageWidth === undefined) {
            pageWidth = Math.ceil(widthOf(page.text));
            root._pageWidths[pageId] = pageWidth;
        }
        turnTo(pageId, page.text, pageWidth, false);

        if (!timed || !root.playing || pageIndex >= pages.length - 1)
            return;
        const nextBoundary = span * (pageIndex + 1) / pages.length;
        if (nextBoundary > relMs) {
            nextCueTimer.interval = Math.max(16, Math.min(60000, nextBoundary - relMs));
            nextCueTimer.start();
        }
    }

    function wordPageMetrics(page): var {
        const key = root._lineKey + "/" + page.first;
        const cached = root._wordMetrics[key];
        if (cached)
            return cached;
        const prefixes = [0];
        let text = "";
        for (let i = page.first; i <= page.last; i += 1) {
            text += String(root.words[i].text || "");
            prefixes.push(widthOf(text));
        }
        root._wordMetrics[key] = prefixes;
        return prefixes;
    }

    function turnTo(key, pageText, fillPx, isKaraoke): void {
        if (key === root._pageKey) {
            currentFace.fill = fillPx;
            currentFace.karaoke = isKaraoke;
            return;
        }
        root._pageKey = key;
        slideAnim.stop();
        const canAnimate = root.animationsEnabled && currentFace.text.length > 0 && pageText.length > 0;
        outgoingFace.text = canAnimate ? currentFace.text : "";
        outgoingFace.fill = currentFace.fill;
        outgoingFace.karaoke = currentFace.karaoke;

        root._snapping = true;
        currentFace.text = pageText;
        currentFace.fill = fillPx;
        currentFace.karaoke = isKaraoke;
        root._snapping = false;

        root._shift = canAnimate ? 1 : 0;
        if (canAnimate)
            slideAnim.start();
    }

    function clearLine(): void {
        stopAnimations();
        root._pagedKey = "";
        root._pageKey = "";
        root._pages = [];
        root._wordMetrics = ({});
        root._pageWidths = ({});
        outgoingFace.text = "";
        root._snapping = true;
        currentFace.text = "";
        currentFace.fill = 0;
        currentFace.karaoke = false;
        root._snapping = false;
        root._shift = 0;
    }

    Timer {
        id: nextCueTimer
        repeat: false
        onTriggered: root.place()
    }

    M3.SpatialAnim {
        id: slideAnim
        speed: M3Motion.fast
        target: root
        property: "_shift"
        to: 0
        onFinished: outgoingFace.text = ""
    }

    M3.EffectsAnim {
        id: sweepMotion
        speed: M3Motion.fast
        target: currentFace
        property: "fill"
    }

    StyledText {
        id: measure
        visible: false
        useNumericFont: false
        font.family: root.fontFamily
        font.pixelSize: root.fontPixelSize
        font.weight: root.fontWeight
        lineHeightMode: root.fixedLineHeight > 0 ? Text.FixedHeight : Text.ProportionalHeight
        lineHeight: root.fixedLineHeight > 0 ? root.fixedLineHeight : 1.0
        wrapMode: Text.NoWrap
        elide: Text.ElideNone
    }

    StyledText {
        id: fullMeasure
        visible: false
        useNumericFont: false
        text: root.text
        font.family: root.fontFamily
        font.pixelSize: root.fontPixelSize
        font.weight: root.fontWeight
        wrapMode: Text.NoWrap
        elide: Text.ElideNone
    }

    StyledText {
        id: pageMeasure
        visible: false
        useNumericFont: false
        text: currentFace.text
        font.family: root.fontFamily
        font.pixelSize: root.fontPixelSize
        font.weight: root.fontWeight
        wrapMode: Text.NoWrap
        elide: Text.ElideNone
    }

    component LyricFaceSlot: Item {
        id: face
        property string text: ""
        property real fill: 0
        property bool karaoke: false

        readonly property int textWidth: Math.ceil(baseLine.implicitWidth)
        readonly property int textX: root.horizontalAlignment === Text.AlignHCenter ? Math.max(0, Math.round((face.width - textWidth) / 2)) : 0

        width: Math.round(root.width)
        height: root.height

        StyledText {
            id: baseLine
            anchors.verticalCenter: parent.verticalCenter
            x: face.textX
            text: face.text
            useNumericFont: false
            font.family: root.fontFamily
            font.pixelSize: root.fontPixelSize
            font.weight: root.fontWeight
            lineHeightMode: root.fixedLineHeight > 0 ? Text.FixedHeight : Text.ProportionalHeight
            lineHeight: root.fixedLineHeight > 0 ? root.fixedLineHeight : 1.0
            color: face.karaoke ? root.dimColor : root.color
            wrapMode: Text.NoWrap
            elide: Text.ElideNone
        }

        Item {
            visible: face.karaoke
            x: face.textX
            y: 0
            width: Math.max(0, Math.min(face.textWidth, face.fill))
            height: face.height
            clip: true

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                x: 0
                text: face.text
                useNumericFont: false
                font.family: root.fontFamily
                font.pixelSize: root.fontPixelSize
                font.weight: root.fontWeight
                lineHeightMode: root.fixedLineHeight > 0 ? Text.FixedHeight : Text.ProportionalHeight
                lineHeight: root.fixedLineHeight > 0 ? root.fixedLineHeight : 1.0
                color: root.color
                wrapMode: Text.NoWrap
                elide: Text.ElideNone
            }
        }
    }

    LyricFaceSlot {
        id: outgoingFace
        y: Math.round((root._shift - 1) * root.height * 0.6)
        opacity: root._shift
        visible: text.length > 0
    }

    LyricFaceSlot {
        id: currentFace
        y: Math.round(root._shift * root.height * 0.6)
        opacity: 1 - root._shift
    }
}
