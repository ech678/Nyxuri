"""B3-2 island end4 morph faces contract tests.

Verifies:
  - DiNotifs.qml and DiOsd.qml exist and carry GPL-3 Fork & Trim headers
  - DiNotifs connects to DateTime, ThemeService, and NotificationService actions
  - DiOsd connects to dynamic island OSD bindings and VolumeService
  - DynamicIsland.qml contentProviders registers the timer face and alwaysWinIds
  - DynamicIsland.qml connects to RecordingService, AudioRecordingService,
    VolumeService, BrightnessService, KeyboardIndicators
  - No bare import qs statements in the end4 bundle
"""

import json
import os
import subprocess
import unittest
from tests.utils import REPO_ROOT as REPO_ROOT_PATH
from tests.shell.bar._bar import bar_file, bar_path, bar_files

REPO_ROOT = str(REPO_ROOT_PATH)
END4_DIR = os.path.join(REPO_ROOT, "shell", "plugins", "bar")


def read_end4(filename):
    with open(bar_file(filename), "r", encoding="utf-8") as f:
        return f.read()


def run_island_model(expr):
    model = bar_path("IslandModel.js")
    lines = model.read_text(encoding="utf-8").splitlines()
    if lines and lines[0].strip() == ".pragma library":
        lines = lines[1:]
    result = subprocess.run(["node", "-"], input="\n".join(lines) + "\n" + expr,
                            capture_output=True, text=True, check=True)
    return json.loads(result.stdout.strip().splitlines()[-1])


class IslandEnd4FacesContractTest(unittest.TestCase):

    def test_end4_files_exist(self):
        expected_files = [
            "DynamicIsland.qml",
            "DiIdle.qml",
            "DiLyrics.qml",
            "DiNotifs.qml",
            "DiOsd.qml",
        ]
        for name in expected_files:
            path = bar_file(name)
            self.assertTrue(os.path.isfile(path), f"Missing {name} in {END4_DIR}")

    def test_fork_and_trim_headers(self):
        for name in ["DynamicIsland.qml", "DiIdle.qml", "DiNotifs.qml", "DiOsd.qml"]:
            content = read_end4(name)
            self.assertIn("Fork & Trim: end4-pC", content, f"{name} missing Fork & Trim header")
            self.assertIn("GPL-3", content, f"{name} missing GPL-3 notice")

    def test_no_bare_import_qs(self):
        for name in ["DynamicIsland.qml", "DiIdle.qml", "DiLyrics.qml", "DiNotifs.qml", "DiOsd.qml"]:
            content = read_end4(name)
            for line in content.splitlines():
                stripped = line.strip()
                self.assertFalse(
                    stripped == "import qs" or stripped.startswith("import qs "),
                    f"{name} contains invalid bare 'import qs': {line}"
                )

    def test_di_notifs_contracts(self):
        content = read_end4("DiNotifs.qml")
        self.assertIn("IconThemeService.resolveIcon", content)
        self.assertIn("DateTime.hours", content)
        self.assertIn("NotificationService.dismissPopup", content)
        self.assertIn("NotificationService.invokeDefaultAction", content)
        self.assertIn("MaterialShapeWrappedMaterialSymbol", content)

    def test_di_osd_contracts(self):
        content = read_end4("DiOsd.qml")
        self.assertIn('di.iconForProviderId("osd")', content)
        self.assertIn("di.osdValueText()", content)
        self.assertIn("VolumeService", content)
        self.assertIn("MaterialShapeWrappedMaterialSymbol", content)

    def test_dynamic_island_providers_and_services(self):
        content = read_end4("DynamicIsland.qml")
        # All provider IDs present in contentProviders
        for provider_id in ['id: "osd"', 'id: "notification"', 'id: "battery"',
                            'id: "lyrics"']:
            self.assertIn(provider_id, content, f"contentProviders missing {provider_id}")
        # Timer and recording faces are wired to shared services.
        self.assertIn('id: "timer"', content)
        self.assertIn("DiTimers", content)
        self.assertIn("TimerState", content)
        self.assertIn("function timerValueText()", content)
        self.assertIn("function toggleActiveTimer()", content)
        self.assertIn('id: "recording"', content)
        self.assertIn("DiRecording", content)
        self.assertIn("RecordingService", content)
        self.assertIn("AudioRecordingService", content)
        self.assertIn("function recordingStop()", content)

        # Preemption list contains osd and notification
        self.assertIn('"osd"', content)
        self.assertIn('"notification"', content)
        self.assertIn('"battery"', content)

        # Volume/brightness/keyboard OSD producers (B8.4): the island owns the
        # only writer of GlobalStates.osdKind, and defines what DiOsd reads.
        self.assertIn('GlobalStates.osdKind !== ""', content)
        self.assertIn("function osdValueText()", content)
        self.assertIn("VolumeService", content)
        self.assertIn("BrightnessService", content)
        self.assertIn("KeyboardIndicators", content)
        # Legacy island stopRecording IPC stays retired; the recording face
        # talks to the service instead.
        self.assertNotIn("stopRecording", content)

    def test_dynamic_island_lyrics_provider_width_and_face_hold(self):
        content = read_end4("DynamicIsland.qml")
        self.assertIn("readonly property var lyricsProviderEntry", content)
        self.assertNotIn("width: root.lyricsWidth", content)
        entry = content[content.index("readonly property var lyricsProviderEntry"):content.index("function providerWidth(")]
        self.assertNotIn("width:", entry)
        self.assertIn("component: lyricsComponent", entry)
        self.assertIn("railLength: 88", entry)
        self.assertIn("active: root.hasLyricsFace || root.lyricsLoadingHold || root._lyricsHoldActive", entry)
        self.assertIn("function providerWidth(provider)", content)
        self.assertIn('if (provider && provider.id === "lyrics")', content)
        self.assertIn("return root.lyricsWidth;", content)
        self.assertIn("return provider?.width ?? root.idleWidth;", content)
        self.assertEqual(content.count("root.providerWidth(root.displayedProvider)"), 2)
        self.assertIn("implicitWidth: root.vertical ? root.railCrossSize : root.providerWidth(root.displayedProvider) + root.detachedBadgeExtent * 2", content)
        self.assertIn("width: root.vertical ? root.railCrossSize : root.providerWidth(root.displayedProvider)", content)
        for token in (
            "readonly property bool lyricsFaceWanted: root.hasLyricsFace || root.lyricsLoadingHold",
            "readonly property bool lyricsFaceAllowed: PersonalizationConfig.islandShowLyrics && (root.lyricsAutoSwitch || root.manualFocusId === \"lyrics\")",
            "readonly property bool lyricsFaceCandidate: root.activePlayer !== null && root.lyricsFaceAllowed",
            "property bool _lyricsHoldActive: false",
            "interval: 300",
            "onTriggered: root._lyricsHoldActive = false",
            "root._lyricsHoldActive = root.lyricsFaceWanted",
            "onLyricsFaceWantedChanged:",
            "onLyricsFaceCandidateChanged:",
            "else if (root.lyricsFaceCandidate || (root.lyricsFaceAllowed && root._lyricsHoldActive))",
            "if (root.lyricsFaceAllowed)",
        ):
            self.assertIn(token, content)

    def test_di_idle_three_segments_and_bell_retired(self):
        """D1: three-segment idle face (avatar left / clock centered / status
        right) and the notification bell is gone — unread belongs to the
        SystemIcons notification slot, the Revealer jitter died with it."""
        content = read_end4("DiIdle.qml")
        # The bell (unrevealed Revealer + notifications glyph + unread count)
        # must not come back.
        self.assertNotIn('"notifications"', content)
        self.assertNotIn("NotificationService.unread", content)
        self.assertNotIn("requestSidebarToggle(\"dashboard\")", content)
        # Three segments: avatar left-anchored, satellite centered, status
        # icons right-anchored. 批三: the rail face stacks the same three
        # segments along the track; the satellite centers via explicit x/y
        # (conditional anchors are forbidden) and the weather satellite
        # picks its row/column twin by axis.
        self.assertIn("id: statusIconsRow", content)
        self.assertIn("id: statusIconsColumn", content)
        self.assertIn("x: (parent.width - width) / 2", content)
        self.assertIn('sourceComponent: diIdleRoot.satellite === "clock" ? clockComponent : diIdleRoot.satellite === "weather" ? (diIdleRoot.railFace ? weatherComponent : weatherRowComponent) : null', content)
        # The idle width contract still feeds the island host; the rail
        # length rides the批三 callback.
        self.assertIn("di.idleTextContentWidth", content)
        self.assertIn("di.idleRailContentLength = diIdleRoot.computedRailLength", content)

    def test_di_lyrics_replaces_media_face(self):
        """DiMedia is removed; DiLyrics is the sole music/lyrics face with optional left media icon."""
        self.assertFalse(os.path.exists(bar_file("DiMedia.qml")))
        content = read_end4("DiLyrics.qml")
        self.assertIn('di.option("showMediaArt")', content)
        self.assertIn('di.option("lyricsKeepClock")', content)
        self.assertIn("LyricsService.displayText", content)
        self.assertIn("di.activePlayer?.trackArtUrl", content)
        self.assertIn("visible: di.vertical", content)
        self.assertIn("visible: !di.vertical", content)


class IslandModelTest(unittest.TestCase):
    def test_provider_priority_badges_and_rail_lengths(self):
        out = run_island_model("""
const providers = [
  {id: "notification", active: false},
  {id: "battery", active: false},
  {id: "osd", active: false},
  {id: "lyrics", active: true, autoSwitch: false, railLength: 88},
  {id: "timer", active: true, autoSwitch: true, railLength: 92},
  {id: "recording", active: true, autoSwitch: true, railLength: 92}
];
const always = ALWAYS_WIN_IDS;
const osdOn = providers.map(p => p.id === "osd" ? {id: "osd", active: true} : p);
const others = activeOthers(osdOn, always);
const auto = autoOthers(others);
console.log(JSON.stringify({
  always,
  alwaysWin: isAlwaysWin({id: "battery"}, always),
  forceIdleHidden: displayedProvider({id: "timer"}, true, false),
  forcedTop: activeProvider(osdOn, always, "lyrics"),
  manualFocus: activeProvider(providers, always, "lyrics"),
  autoFallback: activeProvider(providers, always, ""),
  noProvider: activeProvider([{id: "lyrics", active: false}], always, ""),
  others: others.map(p => p.id),
  auto: auto.map(p => p.id),
  inline: badgeProviders("inline", others, "inline").length,
  detached: badgeProviders("detached", others, "detached").length,
  inlineEmpty: badgeProviders("inline", others, "detached").length,
  badgeRow: detachedBadgeExtent(false, 2, 6, 32),
  badgeRail: detachedBadgeExtent(true, 2, 6, 32),
  railIdle: railPillLength(null, 36, 120, 0),
  railLyrics: railPillLength({id: "lyrics", railLength: 88}, 36, 120, 140),
  railFace: railPillLength({id: "timer", railLength: 92}, 36, 120, 140),
  railFallback: railPillLength({id: "recording"}, 36, 120, 140)
}));
""")
        self.assertEqual(out["always"], ["notification", "battery", "osd"])
        self.assertTrue(out["alwaysWin"])
        self.assertIsNone(out["forceIdleHidden"])
        self.assertEqual(out["forcedTop"]["id"], "osd")
        self.assertEqual(out["manualFocus"]["id"], "lyrics")
        self.assertEqual(out["autoFallback"]["id"], "timer")
        self.assertIsNone(out["noProvider"])
        self.assertEqual(out["others"], ["lyrics", "timer", "recording"])
        self.assertEqual(out["auto"], ["timer", "recording"])
        self.assertEqual(out["inline"], 3)
        self.assertEqual(out["detached"], 3)
        self.assertEqual(out["inlineEmpty"], 0)
        self.assertEqual(out["badgeRow"], 76)
        self.assertEqual(out["badgeRail"], 0)
        self.assertEqual(out["railIdle"], 120)
        self.assertEqual(out["railLyrics"], 140)
        self.assertEqual(out["railFace"], 92)
        self.assertEqual(out["railFallback"], 72)

    def test_osd_and_battery_resolution(self):
        out = run_island_model("""
const reads = [];
const lazy = name => () => { reads.push(name); return 0; };
const osd = {
  brightness: osdValueText("brightness", {brightness: () => 0.426, keyboard: lazy("kb"), volume: lazy("vol")}),
  keyboard: osdValueText("keyboard", {brightness: lazy("br"), keyboard: () => "CAPS", volume: lazy("vol")}),
  volume: osdValueText("volume", {brightness: lazy("br"), keyboard: lazy("kb"), volume: () => 0.07}),
  iconBrightness: osdIcon("brightness", {keyboard: lazy("kb"), muted: lazy("mute")}),
  iconKeyboard: osdIcon("keyboard", {keyboard: () => "keyboard_capslock", muted: lazy("mute")}),
  iconMuted: osdIcon("volume", {keyboard: lazy("kb"), muted: () => true}),
  iconVolume: osdIcon("volume", {keyboard: lazy("kb"), muted: () => false})
};
const translate = text => "T:" + text;
const battery = {
  bolt: batteryIcon("critical", true, 0.05),
  alert: batteryIcon("low", false, 0.1),
  f1: batteryIcon("low", false, 0.2),
  f2: batteryIcon("low", false, 0.4),
  f3: batteryIcon("low", false, 0.6),
  f4: batteryIcon("low", false, 0.8),
  f5: batteryIcon("low", false, 0.99),
  full: batteryIcon("low", false, 1),
  statusCritical: batteryStatusText("critical", translate),
  statusCharging: batteryStatusText("charging", translate),
  statusLow: batteryStatusText("low", translate),
  colorCharging: batteryAlertColor("charging", {success: "#0f0", error: "#f00"}),
  colorLow: batteryAlertColor("low", {success: "#0f0", error: "#f00"})
};
console.log(JSON.stringify({osd, battery, reads}));
""")
        self.assertEqual(out["osd"]["brightness"], "43")
        self.assertEqual(out["osd"]["keyboard"], "CAPS")
        self.assertEqual(out["osd"]["volume"], "7")
        self.assertEqual(out["osd"]["iconBrightness"], "light_mode")
        self.assertEqual(out["osd"]["iconKeyboard"], "keyboard_capslock")
        self.assertEqual(out["osd"]["iconMuted"], "volume_off")
        self.assertEqual(out["osd"]["iconVolume"], "volume_up")
        self.assertEqual(out["reads"], [])
        self.assertEqual(out["battery"], {
            "bolt": "battery_android_frame_bolt",
            "alert": "battery_android_frame_alert",
            "f1": "battery_android_frame_1",
            "f2": "battery_android_frame_2",
            "f3": "battery_android_frame_3",
            "f4": "battery_android_frame_4",
            "f5": "battery_android_frame_5",
            "full": "battery_android_full",
            "statusCritical": "T:Critical Battery",
            "statusCharging": "T:Charging",
            "statusLow": "T:Low Battery",
            "colorCharging": "#0f0",
            "colorLow": "#f00",
        })

    def test_recording_screencast_and_provider_icons(self):
        out = run_island_model("""
const reads = [];
const lazy = (name, value) => () => { reads.push(name); return value; };
const elapsed = {
  video: recordingElapsedText({videoActive: true, videoElapsed: () => "00:12", audioActive: true, audioElapsed: lazy("audio", "00:30"), screencast: lazy("cast", "cast")}),
  audio: recordingElapsedText({videoActive: false, videoElapsed: lazy("video", "00:12"), audioActive: true, audioElapsed: () => "00:30", screencast: lazy("cast", "cast")}),
  cast: recordingElapsedText({videoActive: false, videoElapsed: lazy("video", "00:12"), audioActive: false, audioElapsed: lazy("audio", "00:30"), screencast: () => "Focused window"}),
  idle: recordingElapsedText({videoActive: false, videoElapsed: lazy("video", "00:12"), audioActive: false, audioElapsed: lazy("audio", "00:30"), screencast: () => ""})
};
const icons = {
  gif: recordingControlIcon({videoActive: true, videoType: () => "gif", audioActive: true, audioTarget: lazy("target", "system"), screencastActive: lazy("cast", true)}),
  video: recordingControlIcon({videoActive: true, videoType: () => "output", audioActive: false, audioTarget: lazy("target", "system"), screencastActive: lazy("cast", true)}),
  system: recordingControlIcon({videoActive: false, videoType: lazy("type", "gif"), audioActive: true, audioTarget: () => "system", screencastActive: lazy("cast", true)}),
  mic: recordingControlIcon({videoActive: false, videoType: lazy("type", "gif"), audioActive: true, audioTarget: () => "microphone", screencastActive: lazy("cast", true)}),
  cast: recordingControlIcon({videoActive: false, videoType: lazy("type", "gif"), audioActive: false, audioTarget: lazy("target", "system"), screencastActive: () => true}),
  idle: recordingControlIcon({videoActive: false, videoType: lazy("type", "gif"), audioActive: false, audioTarget: lazy("target", "system"), screencastActive: () => false})
};
const translate = text => "T:" + text;
const casts = {
  target: screencastText({target: "DP-1", kind: "follow_window", translate}),
  window: screencastText({target: "", kind: "follow_window", translate}),
  output: screencastText({target: "", kind: "follow_output", translate}),
  screen: screencastText({target: "", kind: "other", translate})
};
const providerReads = [];
const iconsFor = name => () => { providerReads.push(name); return name; };
const providerIcons = ["lyrics", "battery", "osd", "timer", "recording", "unknown"].map(id => providerIcon(id, {
  battery: iconsFor("battery"),
  osd: iconsFor("osd"),
  timer: iconsFor("timer"),
  recording: iconsFor("recording")
}));
console.log(JSON.stringify({elapsed, icons, casts, providerIcons, reads, providerReads}));
""")
        self.assertEqual(out["elapsed"], {"video": "00:12", "audio": "00:30", "cast": "Focused window", "idle": "00:00"})
        self.assertEqual(out["icons"], {
            "gif": "gif_box", "video": "videocam", "system": "speaker",
            "mic": "mic", "cast": "screen_share", "idle": "fiber_manual_record",
        })
        self.assertEqual(out["casts"], {
            "target": "DP-1", "window": "T:Focused window",
            "output": "T:Focused output", "screen": "T:Screen sharing",
        })
        self.assertEqual(out["providerIcons"], ["lyrics", "battery", "osd", "timer", "recording", "circle"])
        self.assertEqual(out["reads"], [])
        self.assertEqual(out["providerReads"], ["battery", "osd", "timer", "recording"])

    def test_dynamic_island_delegates_to_the_model(self):
        content = read_end4("DynamicIsland.qml")
        self.assertIn('import "IslandModel.js" as IslandModel', content)
        for call in (
            "IslandModel.isAlwaysWin(root.activeProvider, root.alwaysWinIds)",
            "IslandModel.activeProvider(root.contentProviders, root.alwaysWinIds, root.manualFocusId)",
            "IslandModel.railPillLength(root.displayedProvider, root.railCrossSize, root.idleRailContentLength, root.lyricsRailContentLength)",
            "IslandModel.osdValueText(root.osdKind,",
            "IslandModel.batteryIcon(root.batteryAlertKind, Battery.isCharging, Battery.percentage)",
            "IslandModel.recordingElapsedText(",
        ):
            self.assertIn(call, content)


if __name__ == "__main__":
    unittest.main()
