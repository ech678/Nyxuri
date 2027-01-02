pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.commons.i18n
import "LyricsMath.js" as LyricsMath

Singleton {
    id: root

    readonly property string scriptPath: String(Quickshell.env("NYXURI_LYRICS_SCRIPT") || (Paths.lyricsScriptsDir + "/kugou_lyrics.py"))
    readonly property string pythonBinary: String(Quickshell.env("NYXURI_LYRICS_PYTHON") || "python3")

    property string state: "idle"
    property string errorMessage: ""
    property var lines: []
    property string source: ""
    property bool matched: false
    property string translationKind: "none"
    property string trackKey: ""
    property int activeIndex: -1
    property double fetchedAtMs: 0
    property var cache: ({})

    property int _generation: 0
    property string _pendingTitle: ""
    property string _pendingArtist: ""
    property double _pendingDuration: 0
    property bool _forceRefresh: false
    property var _pendingFetch: null
    property bool _positionLease: false

    readonly property bool ready: root.state === "ready" && root.lines.length > 0
    readonly property bool activeConsumer: PersonalizationConfig.islandInLayout && PersonalizationConfig.islandShowLyrics

    function syncPositionLease(): void {
        if (root.activeConsumer && !root._positionLease) {
            root._positionLease = true;
            MediaService.acquirePositionTracking();
        } else if (!root.activeConsumer && root._positionLease) {
            root._positionLease = false;
            MediaService.releasePositionTracking();
        }
    }

    onActiveConsumerChanged: {
        root.syncPositionLease();
        if (root.activeConsumer)
            root.sync();
        else
            root.reset();
    }
    readonly property bool showTranslation: PersonalizationConfig.lyricShowTranslation
    readonly property string secondaryMode: PersonalizationConfig.lyricSecondaryMode
    readonly property bool loading: root.state === "loading"
    readonly property var activeLine: root.activeIndex >= 0 && root.activeIndex < root.lines.length ? root.lines[root.activeIndex] : null
    readonly property string activeText: root.activeLine ? String(root.activeLine.text || "") : ""
    readonly property string activeTranslation: root.activeLine ? String(root.activeLine.translation || "") : ""
    readonly property string activeRomaji: root.activeLine ? String(root.activeLine.romaji || "") : ""
    readonly property string activeSecondaryText: {
        if (!root.showTranslation)
            return "";
        if (root.secondaryMode === "romaji")
            return root.activeRomaji;
        if (root.secondaryMode === "translation")
            return root.activeTranslation;
        return root.activeTranslation.length > 0 ? root.activeTranslation : root.activeRomaji;
    }
    readonly property var activeWords: root.activeLine && Array.isArray(root.activeLine.words) ? root.activeLine.words : []
    readonly property string nextText: root.activeIndex + 1 >= 0 && root.activeIndex + 1 < root.lines.length ? String(root.lines[root.activeIndex + 1].text || "") : ""
    readonly property string displayText: root.activeText.length > 0 ? root.activeText : root.nextText
    property bool isInstrumental: false

    // Monotonic wall-clock anchor (end4-pC / dux-shell pattern) so normal
    // playback never suffers 500ms MPRIS polling lag or staircase jumps.
    property double _anchorPosMs: 0
    property double _anchorWallMs: 0
    property bool _anchorPlaying: false
    property real _anchorRate: 1.0
    property bool _pendingForceResync: false

    signal positionResynced(real positionMs)

    function player() {
        return MediaService.barActive;
    }

    function title() {
        const current = root.player();
        return current ? String(current.trackTitle || "") : "";
    }

    function artist() {
        const current = root.player();
        return current ? String(current.trackArtist || "") : "";
    }

    function duration() {
        const current = root.player();
        return current ? Math.max(0, Number(current.length) || 0) : 0;
    }

    function rawAnchoredMs() {
        const current = root.player();
        if (!current)
            return 0;
        if (!root._anchorPlaying || root._anchorWallMs <= 0)
            return Math.max(0, root._anchorPosMs);
        const elapsed = Math.max(0, Date.now() - root._anchorWallMs);
        return Math.max(0, root._anchorPosMs + elapsed * root._anchorRate);
    }

    function positionMs() {
        const current = root.player();
        if (!current)
            return 0;
        return Math.max(0, root.rawAnchoredMs() + Number(PersonalizationConfig.lyricOffsetMs || 0));
    }

    function currentPositionMs(): real {
        return root.positionMs();
    }

    function reanchor(force) {
        const current = root.player();
        if (!current) {
            root._anchorPosMs = 0;
            root._anchorWallMs = 0;
            root._anchorPlaying = false;
            return;
        }
        const reportedSec = Number(current.position);
        const fallbackSec = (current === MediaService.active) ? Number(MediaService.currentPosition) : 0;
        const reportedMs = Math.max(0, (Number.isFinite(reportedSec) && reportedSec >= 0 ? reportedSec : Math.max(0, fallbackSec || 0)) * 1000);
        const projectedMs = root.rawAnchoredMs();
        const playing = !!current.isPlaying;
        const rate = (Number(current.rate) > 0 && Number.isFinite(Number(current.rate))) ? Number(current.rate) : 1.0;

        if (force || root._anchorWallMs <= 0 || playing !== root._anchorPlaying || Math.abs(reportedMs - projectedMs) > 350) {
            root._anchorPosMs = reportedMs;
            root._anchorWallMs = Date.now();
            root._anchorPlaying = playing;
            root._anchorRate = rate;
            root.updateActiveIndex();
            root.positionResynced(root.positionMs());
        } else {
            root._anchorRate = rate;
        }
    }

    function resync(force) {
        const current = root.player();
        if (!current)
            return;
        root._pendingForceResync = root._pendingForceResync || (force === true);
        if (typeof current.positionChanged === "function")
            current.positionChanged();
        readPositionTimer.restart();
    }

    function cleanSecondary(raw, primaryText) {
        const cleaned = String(raw || "").replace(/\s+/g, " ").trim();
        if (cleaned.length === 0)
            return "";
        if (/^(\/+|-+|—+|~+)$/.test(cleaned))
            return "";
        if (primaryText && cleaned === String(primaryText).trim())
            return "";
        return cleaned;
    }

    function reset() {
        root._generation += 1;
        root._pendingFetch = null;
        fetchProcess.running = false;
        fetchTimeout.stop();
        boundaryTimer.stop();
        readPositionTimer.stop();
        playerLostTimer.stop();
        root._anchorPosMs = 0;
        root._anchorWallMs = 0;
        root._anchorPlaying = false;
        root._pendingForceResync = false;
        root.state = "idle";
        root.lines = [];
        root.source = "";
        root.errorMessage = "";
        root.activeIndex = -1;
        root.isInstrumental = false;
        root.trackKey = "";
    }

    function parseLines(text, translationLines, romajiLines) {
        const output = [];
        const translations = Array.isArray(translationLines) ? translationLines : [];
        const romajis = Array.isArray(romajiLines) ? romajiLines : [];
        const raw = String(text || "").split("\n");
        let embeddedOffsetMs = 0;
        let translationIndex = 0;

        for (let i = 0; i < raw.length; i += 1) {
            const line = raw[i].trim();
            if (line.length === 0)
                continue;

            const offsetTag = line.match(/^\[offset:([+-]?\d+)\]$/i);
            if (offsetTag) {
                embeddedOffsetMs = Number(offsetTag[1]) || 0;
                continue;
            }

            // KRC timed line: [startMs,durationMs]<offset,dur,0>word...
            const krc = line.match(/^\[(\d+),(\d+)\](.*)$/);
            if (krc) {
                const startMs = Math.max(0, Number(krc[1]) - embeddedOffsetMs);
                const durationMs = Math.max(0, Number(krc[2]) || 0);
                const rawContent = krc[3];

                const words = [];
                const wordRegex = /<(\d+),(\d+),\d+>([^<]*)/g;
                let wordMatch;
                while ((wordMatch = wordRegex.exec(rawContent)) !== null) {
                    const chunk = wordMatch[3].replace(/\[[^\]]*\]/g, "");
                    if (chunk.length > 0) {
                        words.push({
                            "offsetMs": Number(wordMatch[1]) || 0,
                            "durationMs": Math.max(1, Number(wordMatch[2]) || 1),
                            "text": chunk
                        });
                    }
                }

                const content = rawContent.replace(/<[^>]*>/g, "").replace(/\[[^\]]*\]/g, "").trim();
                const rawTrans = translationIndex < translations.length ? translations[translationIndex] : "";
                const rawRomaji = translationIndex < romajis.length ? romajis[translationIndex] : "";
                // Advance once per timed KRC line regardless of empty filler lines so
                // indices stay 1:1 with kugou_lyrics.py's decode_language_tracks().
                translationIndex += 1;

                if (content.length === 0)
                    continue;

                output.push({
                    "timeMs": startMs,
                    "durationMs": durationMs,
                    "text": content,
                    "translation": root.cleanSecondary(rawTrans, content),
                    "romaji": root.cleanSecondary(rawRomaji, content),
                    "words": words
                });
                continue;
            }

            // LRC timed line (supports multiple leading [mm:ss.xx] timestamps).
            const lrcTagRe = /^\[(\d+):(\d+)(?:[.:](\d+))?\]/;
            const timestamps = [];
            let remainder = line;
            let lrcMatch;
            while ((lrcMatch = remainder.match(lrcTagRe)) !== null) {
                const minutes = Number(lrcMatch[1]);
                const seconds = Number(lrcMatch[2]);
                const fracStr = String(lrcMatch[3] || "");
                let fraction = Number(fracStr || 0);
                if (fracStr.length === 2)
                    fraction *= 10;
                else if (fracStr.length === 1)
                    fraction *= 100;
                timestamps.push(Math.max(0, (minutes * 60 + seconds) * 1000 + fraction - embeddedOffsetMs));
                remainder = remainder.slice(lrcMatch[0].length);
            }

            if (timestamps.length === 0) {
                // Non-timed metadata tag ([ar:...], [ti:...], [language:...], etc.)
                // must NOT shift translationIndex.
                continue;
            }

            const content = remainder.replace(/<[^>]*>/g, "").replace(/\[[^\]]*\]/g, "").trim();
            const rawTrans = translationIndex < translations.length ? translations[translationIndex] : "";
            const rawRomaji = translationIndex < romajis.length ? romajis[translationIndex] : "";
            translationIndex += 1;

            if (content.length === 0)
                continue;

            for (let t = 0; t < timestamps.length; t += 1) {
                output.push({
                    "timeMs": timestamps[t],
                    "durationMs": 0,
                    "text": content,
                    "translation": root.cleanSecondary(rawTrans, content),
                    "romaji": root.cleanSecondary(rawRomaji, content),
                    "words": []
                });
            }
        }

        output.sort((left, right) => left.timeMs - right.timeMs);

        // Merge consecutive LRC lines sharing the same timestamp (bilingual LRC from lrclib/etc.)
        const merged = [];
        const hasExternalTracks = translations.length > 0 || romajis.length > 0;
        for (let i = 0; i < output.length; i += 1) {
            const entry = output[i];
            if (!hasExternalTracks && merged.length > 0) {
                const prev = merged[merged.length - 1];
                if (Math.abs(entry.timeMs - prev.timeMs) <= 20) {
                    if (prev.translation.length === 0) {
                        prev.translation = root.cleanSecondary(entry.text, prev.text);
                    } else if (prev.romaji.length === 0) {
                        prev.romaji = root.cleanSecondary(entry.text, prev.text);
                    }
                    continue;
                }
            }
            merged.push(entry);
        }

        // Fill missing durations from consecutive timestamps so karaoke/instrumental timing works for LRC too.
        for (let i = 0; i < merged.length; i += 1) {
            if (merged[i].durationMs <= 0) {
                if (i + 1 < merged.length)
                    merged[i].durationMs = Math.max(400, merged[i + 1].timeMs - merged[i].timeMs);
                else
                    merged[i].durationMs = 5000;
            }
        }

        return merged;
    }

    function adopt(trackKey, parsed, source, matched, translationKind) {
        root.lines = parsed.lines;
        root.source = String(source || "");
        root.matched = matched === true;
        root.translationKind = String(translationKind || "none");
        root.trackKey = trackKey;
        root.errorMessage = "";
        root.state = "ready";
        root.fetchedAtMs = Date.now();
        root.reanchor(true);
        root.resync(true);
    }

    function reportError(message) {
        root.state = "error";
        root.errorMessage = String(message || "");
        root.isInstrumental = false;
        boundaryTimer.stop();
        fetchTimeout.stop();
    }

    function updateActiveIndex() {
        boundaryTimer.stop();
        if (!root.ready) {
            root.activeIndex = -1;
            root.isInstrumental = false;
            return;
        }
        const position = root.positionMs();
        const index = LyricsMath.activeLineIndex(root.lines, position);
        root.activeIndex = index;
        if (index >= 0 && index + 1 < root.lines.length) {
            const cur = root.lines[index];
            const next = root.lines[index + 1];
            const lineEnd = cur.timeMs + (cur.durationMs > 0 ? cur.durationMs : 5000);
            root.isInstrumental = (next.timeMs - lineEnd > 2500) && (position > lineEnd + 1200);
        } else {
            root.isInstrumental = false;
        }

        if (root._anchorPlaying && index + 1 < root.lines.length) {
            const nextLine = root.lines[index + 1];
            const delayMs = Math.max(16, Math.ceil((nextLine.timeMs - position) / Math.max(0.25, root._anchorRate)));
            boundaryTimer.interval = Math.min(60000, delayMs);
            boundaryTimer.start();
        }
    }

    function sync() {
        if (!root.activeConsumer) {
            if (root.state !== "idle")
                root.reset();
            return;
        }
        const current = root.player();
        if (!current) {
            if (root.state === "ready" || root.state === "loading")
                playerLostTimer.restart();
            else if (root.state !== "idle")
                root.reset();
            return;
        }
        playerLostTimer.stop();
        const nextTitle = root.title();
        const nextArtist = root.artist();
        if (nextTitle.trim().length === 0) {
            if (root.state !== "idle")
                root.reset();
            return;
        }
        const key = nextTitle + "|" + nextArtist + "|" + PersonalizationConfig.lyricSource;
        if (key === root.trackKey && (root.state === "ready" || root.state === "loading"))
            return;
        if (root.cache[key] !== undefined) {
            const cached = root.cache[key];
            root.adopt(key, cached.parsed, cached.source, cached.matched, cached.translationKind);
            return;
        }
        root.fetch(nextTitle, nextArtist, root.duration(), key);
    }

    function fetch(title, artist, trackDuration, key) {
        root._generation += 1;
        const generation = root._generation;
        const sourcePref = String(PersonalizationConfig.lyricSource || "kugou");
        const forceRefresh = root._forceRefresh;
        root._forceRefresh = false;
        root.state = "loading";
        root.errorMessage = "";
        root.lines = [];
        root.activeIndex = -1;
        root.trackKey = key;
        root._pendingTitle = title;
        root._pendingArtist = artist;
        root._pendingDuration = trackDuration;
        root._pendingFetch = {
            "generation": generation,
            "title": title,
            "artist": artist,
            "duration": trackDuration,
            "key": key,
            "source": sourcePref,
            "force": forceRefresh
        };
        if (fetchProcess.running) {
            fetchProcess.running = false;
            fetchTimeout.restart();
            return;
        }
        root.startFetch(root._pendingFetch);
    }

    function startFetch(request) {
        if (!request || request.generation !== root._generation)
            return;
        root._pendingFetch = null;
        const generation = request.generation;
        const forceRefresh = request.force === true;
        fetchProcess.requestGeneration = generation;
        fetchProcess.requestKey = request.key;
        const args = [root.pythonBinary, root.scriptPath, request.title, request.artist, String(request.duration), "--source", request.source];
        if (forceRefresh)
            args.push("--refresh");
        fetchProcess.command = args;
        fetchProcess.running = true;
        fetchTimeout.restart();
    }

    function handleOutput(text, requestKey, requestGeneration) {
        if (requestGeneration !== undefined && requestGeneration !== root._generation)
            return;
        if (text === undefined || text === null)
            return;
        let document;
        try {
            document = JSON.parse(String(text));
        } catch (error) {
            root.reportError(I18n.tr("Lyrics response is invalid"));
            return;
        }
        if (!document || typeof document !== "object") {
            root.reportError(I18n.tr("Lyrics response is invalid"));
            return;
        }
        const rawLyrics = String(document.lyrics || "");
        if (rawLyrics.trim().length === 0) {
            root.state = "idle";
            root.lines = [];
            root.source = String(document.source || "none");
            return;
        }
        const parsed = {
            "lines": root.parseLines(rawLyrics, document.translationLines, document.romajiLines)
        };
        if (parsed.lines.length === 0) {
            root.state = "idle";
            root.lines = [];
            root.source = String(document.source || "none");
            return;
        }
        const key = String(requestKey || (root._pendingTitle + "|" + root._pendingArtist + "|" + PersonalizationConfig.lyricSource));
        root.cache[key] = {
            "parsed": parsed,
            "source": String(document.source || ""),
            "matched": document.matched === true,
            "translationKind": String(document.translation || "none")
        };
        const cachedKeys = Object.keys(root.cache);
        if (cachedKeys.length > 32) {
            for (let i = 0; i < cachedKeys.length - 32; i += 1)
                delete root.cache[cachedKeys[i]];
        }
        root.adopt(key, parsed, document.source, document.matched === true, document.translation);
    }

    function refresh() {
        root.cache = ({});
        root.trackKey = "";
        root._forceRefresh = true;
        root.sync();
    }

    Component.onCompleted: {
        root.syncPositionLease();
        root.sync();
    }

    Component.onDestruction: {
        if (root._positionLease) {
            root._positionLease = false;
            MediaService.releasePositionTracking();
        }
        root._pendingFetch = null;
        fetchProcess.running = false;
        fetchTimeout.stop();
        boundaryTimer.stop();
        readPositionTimer.stop();
        playerLostTimer.stop();
        driftTimer.stop();
    }

    Connections {
        target: MediaService
        ignoreUnknownSignals: true

        function onBarActiveChanged() {
            root.sync();
        }
    }

    Connections {
        target: MediaService.barActive
        ignoreUnknownSignals: true

        function onTrackTitleChanged() {
            root.sync();
        }

        function onTrackArtistChanged() {
            root.sync();
        }

        function onLengthChanged() {
            root.sync();
        }

        function onIsPlayingChanged() {
            root.reanchor(true);
            root.resync(true);
        }

        function onPositionChanged() {
            root.reanchor(false);
        }
    }

    Connections {
        target: PersonalizationConfig
        function onLyricOffsetMsChanged() {
            root.updateActiveIndex();
            root.positionResynced(root.positionMs());
        }

        function onLyricSourceChanged() {
            root.refresh();
        }
    }

    // Wait ~80ms after calling player.positionChanged() for D-Bus Position to settle.
    Timer {
        id: readPositionTimer
        interval: 80
        repeat: false
        onTriggered: {
            const force = root._pendingForceResync;
            root._pendingForceResync = false;
            root.reanchor(force);
        }
    }

    // Short grace window so MPRIS player instance restarts (e.g. mpv
    // instance-XXXX handoffs) do not flash-reset lyrics state.
    Timer {
        id: playerLostTimer
        interval: 300
        repeat: false
        onTriggered: {
            if (!root.player() && root.state !== "idle")
                root.reset();
        }
    }

    // One-shot exact line boundary wake-up.
    Timer {
        id: boundaryTimer
        repeat: false
        onTriggered: root.updateActiveIndex()
    }

    // Periodic low-frequency drift correction against MPRIS player clock.
    Timer {
        id: driftTimer
        interval: 3000
        repeat: true
        running: root.ready && root._anchorPlaying
        onTriggered: root.resync(false)
    }

    Timer {
        id: fetchTimeout
        interval: 8000
        repeat: false
        onTriggered: {
            if (root.state !== "loading")
                return;
            fetchProcess.running = false;
            root._pendingFetch = null;
            root.reportError(I18n.tr("Lyrics lookup timed out"));
        }
    }

    Process {
        id: fetchProcess
        property int requestGeneration: 0
        property string requestKey: ""

        stdout: StdioCollector {
            onStreamFinished: {
                if (fetchProcess.requestGeneration !== root._generation)
                    return;
                if (root.state !== "loading")
                    return;
                root.handleOutput(this.text, fetchProcess.requestKey, fetchProcess.requestGeneration);
            }
        }
        onExited: exitCode => {
            const current = fetchProcess.requestGeneration === root._generation;
            if (current) {
                fetchTimeout.stop();
                if (root.state === "loading" && exitCode !== 0)
                    root.reportError(I18n.tr("Lyrics lookup failed"));
            }
            if (root._pendingFetch && root._pendingFetch.generation === root._generation)
                Qt.callLater(() => root.startFetch(root._pendingFetch));
        }
    }
}
