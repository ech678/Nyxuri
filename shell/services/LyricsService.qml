pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.commons.i18n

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

    readonly property bool ready: root.state === "ready" && root.lines.length > 0
    readonly property bool activeConsumer: PersonalizationConfig.islandInLayout && (PersonalizationConfig.islandShowLyrics || (PersonalizationConfig.islandShowMediaFace && PersonalizationConfig.lyricMediaFaceEnabled))

    onActiveConsumerChanged: {
        if (root.activeConsumer)
            root.sync();
        else
            root.reset();
    }
    readonly property bool showTranslation: PersonalizationConfig.lyricShowTranslation
    readonly property bool loading: root.state === "loading"
    readonly property string activeText: root.activeIndex >= 0 && root.activeIndex < root.lines.length ? String(root.lines[root.activeIndex].text || "") : ""
    readonly property string activeTranslation: root.activeIndex >= 0 && root.activeIndex < root.lines.length ? String(root.lines[root.activeIndex].translation || "") : ""
    readonly property string nextText: root.activeIndex + 1 >= 0 && root.activeIndex + 1 < root.lines.length ? String(root.lines[root.activeIndex + 1].text || "") : ""
    readonly property string displayText: root.activeText.length > 0 ? root.activeText : root.nextText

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

    function positionMs() {
        const current = root.player();
        if (!current)
            return 0;
        const posSeconds = (current === MediaService.active) ? Number(MediaService.currentPosition) : Number(current.position);
        return Math.max(0, posSeconds || 0) * 1000 + Number(PersonalizationConfig.lyricOffsetMs || 0);
    }

    function reset() {
        root._generation += 1;
        fetchProcess.running = false;
        fetchTimeout.stop();
        root.state = "idle";
        root.lines = [];
        root.source = "";
        root.errorMessage = "";
        root.activeIndex = -1;
        root.trackKey = "";
    }

    function parseLines(text, translationLines) {
        const output = [];
        const translations = Array.isArray(translationLines) ? translationLines : [];
        const raw = String(text || "").split("\n");
        let translationIndex = 0;
        for (let i = 0; i < raw.length; i += 1) {
            let line = raw[i].trim();
            if (line.length === 0)
                continue;
            let timeMs = -1;
            let content = "";
            let lrc = line.match(/^\[(\d+):(\d+)(?:[.:](\d+))?\](.*)$/);
            if (lrc) {
                const minutes = Number(lrc[1]);
                const seconds = Number(lrc[2]);
                let fraction = Number(lrc[3] || 0);
                if (String(lrc[3] || "").length === 2)
                    fraction = fraction * 10;
                else if (String(lrc[3] || "").length === 1)
                    fraction = fraction * 100;
                timeMs = (minutes * 60 + seconds) * 1000 + fraction;
                content = lrc[4];
            } else {
                let krc = line.match(/^\[(\d+),(\d+)\](.*)$/);
                if (krc) {
                    timeMs = Number(krc[1]);
                    content = krc[3];
                }
            }
            if (timeMs < 0 || content.length === 0) {
                if (line.startsWith("["))
                    translationIndex += 1;
                continue;
            }
            content = content.replace(/<[^>]*>/g, "").replace(/\[[^\]]*\]/g, "").trim();
            if (content.length === 0) {
                translationIndex += 1;
                continue;
            }
            output.push({
                "timeMs": timeMs,
                "text": content,
                "translation": translationIndex < translations.length ? String(translations[translationIndex] || "") : ""
            });
            translationIndex += 1;
        }
        output.sort((left, right) => left.timeMs - right.timeMs);
        return output;
    }

    function adopt(trackKey, parsed, source, matched, translationKind) {
        root.state = "ready";
        root.lines = parsed.lines;
        root.source = String(source || "");
        root.matched = matched === true;
        root.translationKind = String(translationKind || "none");
        root.trackKey = trackKey;
        root.errorMessage = "";
        root.fetchedAtMs = Date.now();
        root.updateActiveIndex();
    }

    function reportError(message) {
        root.state = "error";
        root.errorMessage = String(message || "");
        fetchTimeout.stop();
    }

    function updateActiveIndex() {
        if (!root.ready) {
            root.activeIndex = -1;
            return;
        }
        const position = root.positionMs();
        let index = -1;
        for (let i = 0; i < root.lines.length; i += 1) {
            if (root.lines[i].timeMs <= position)
                index = i;
            else
                break;
        }
        root.activeIndex = index;
    }

    function sync() {
        if (!root.activeConsumer) {
            if (root.state !== "idle")
                root.reset();
            return;
        }
        const current = root.player();
        if (!current) {
            if (root.state !== "idle")
                root.reset();
            return;
        }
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
        root.state = "loading";
        root.errorMessage = "";
        root.lines = [];
        root.activeIndex = -1;
        root.trackKey = key;
        root._pendingTitle = title;
        root._pendingArtist = artist;
        root._pendingDuration = trackDuration;
        fetchProcess.running = false;
        fetchProcess.command = [root.pythonBinary, root.scriptPath, title, artist, String(trackDuration), "--source", PersonalizationConfig.lyricSource];
        fetchProcess.running = true;
        fetchTimeout.restart();
        root._generation = generation;
    }

    function handleOutput(text) {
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
            "lines": root.parseLines(rawLyrics, document.translationLines)
        };
        if (parsed.lines.length === 0) {
            root.state = "idle";
            root.lines = [];
            root.source = String(document.source || "none");
            return;
        }
        const key = root._pendingTitle + "|" + root._pendingArtist + "|" + PersonalizationConfig.lyricSource;
        root.cache[key] = {
            "parsed": parsed,
            "source": String(document.source || ""),
            "matched": document.matched === true,
            "translationKind": String(document.translation || "none")
        };
        root.adopt(key, parsed, document.source, document.matched === true, document.translation);
    }

    function refresh() {
        root.cache = ({});
        root.trackKey = "";
        root.sync();
    }

    Component.onCompleted: {
        MediaService.acquirePositionTracking();
        root.sync();
    }

    Component.onDestruction: {
        MediaService.releasePositionTracking();
        fetchProcess.running = false;
        fetchTimeout.stop();
        activeTimer.stop();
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
            root.updateActiveIndex();
        }

        function onPositionChanged() {
            root.updateActiveIndex();
        }
    }

    Timer {
        id: activeTimer
        interval: 250
        repeat: true
        running: root.state === "ready"
        onTriggered: root.updateActiveIndex()
    }

    Timer {
        id: fetchTimeout
        interval: 8000
        repeat: false
        onTriggered: {
            if (root.state !== "loading")
                return;
            fetchProcess.running = false;
            root.reportError(I18n.tr("Lyrics lookup timed out"));
        }
    }

    Process {
        id: fetchProcess
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.state !== "loading")
                    return;
                root.handleOutput(this.text);
            }
        }
        onExited: exitCode => {
            fetchTimeout.stop();
            if (root.state === "loading" && exitCode !== 0)
                root.reportError(I18n.tr("Lyrics lookup failed"));
        }
    }
}
