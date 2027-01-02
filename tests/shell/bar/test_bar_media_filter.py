"""Contract and offscreen Qt6 runtime tests for Bar & Island MPRIS player filtering."""

from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from tests.shell._pc import read_personalization
from tests.utils import REPO_ROOT

SHELL = REPO_ROOT / "shell"
QML_RUNNER = Path("/usr/lib/qt6/bin/qml")


def _read(relative: str) -> str:
    full = SHELL / relative
    if full.name == "PersonalizationConfig.qml":
        return read_personalization(full)
    return full.read_text(encoding="utf-8")


class TestBarMediaFilterContracts(unittest.TestCase):
    """Verify [bar.media] config wiring, service split, and bar/island isolation."""

    def test_schema_and_personalization_config_wire_bar_media(self):
        schema = _read("services/config/SchemaDefs.js")
        self.assertIn("media: {", schema)
        self.assertIn("blockBrowsers: false", schema)
        self.assertIn("blockedPlayers: []", schema)

        pc = _read("services/PersonalizationConfig.qml")
        for token in (
            "property bool barMediaBlockBrowsers: false",
            "property var barMediaBlockedPlayers: []",
            "function normalizedBlockedMediaPlayers(",
            "function setBarMediaBlockBrowsers(",
            "function setBarMediaBlockedPlayers(",
            "const media = configSection(bar.media);",
            '"blockBrowsers": root.barMediaBlockBrowsers',
            '"blockedPlayers": root.barMediaBlockedPlayers.slice()',
        ):
            self.assertIn(token, pc)

    def test_media_service_keeps_active_unfiltered_and_filters_bar_active(self):
        ms = _read("services/media/MediaService.qml")
        self.assertIn('import "../../commons/lib/MediaPlayerFilter.js" as MediaPlayerFilter', ms)
        self.assertIn("readonly property MprisPlayer active:", ms)
        self.assertIn("readonly property var barList:", ms)
        self.assertIn("readonly property MprisPlayer barActive:", ms)
        self.assertIn("function isBarBlocked(player)", ms)

        mc = _read("services/media/MprisController.qml")
        self.assertIn("readonly property var barActivePlayer: MediaService.barActive ?? null", mc)
        self.assertIn("readonly property var barPlayers: MediaService.barList", mc)

    def test_bar_and_island_consumers_use_filtered_player_while_sidebar_and_lock_stay_unfiltered(self):
        media = _read("plugins/bar/widgets/media/Media.qml")
        self.assertIn("readonly property MprisPlayer activePlayer: MprisController.barActivePlayer", media)
        self.assertNotIn("MprisController.filteredPlayers", media)
        self.assertIn("player: root.activePlayer", media)

        popup = _read("plugins/bar/widgets/media/BarMediaPopup.qml")
        self.assertIn("property var player: MprisController.barActivePlayer", popup)

        island = _read("plugins/bar/island/DynamicIsland.qml")
        self.assertIn("readonly property var activePlayer: MediaService.barActive ?? null", island)
        self.assertIn("root.activePlayer !== null && LyricsService.ready", island)
        di_lyrics = _read("plugins/bar/island/DiLyrics.qml")
        self.assertIn("di.activePlayer?.trackArtUrl", di_lyrics)

        visualizer = _read("plugins/bar/widgets/media/VisualizerWidget.qml")
        self.assertIn("readonly property MprisPlayer activePlayer: MprisController.barActivePlayer", visualizer)

        island_vis = _read("services/media/IslandVisualizerService.qml")
        self.assertIn("readonly property var activePlayer: MediaService.barActive", island_vis)

        lyrics = _read("services/media/LyricsService.qml")
        self.assertIn("return MediaService.barActive;", lyrics)
        self.assertIn("function onBarActiveChanged()", lyrics)

        sidebar_card = _read("plugins/sidebars/quicksettings/MediaPlayerCard.qml")
        self.assertIn("MediaService.active ?? null", sidebar_card)

        lock_card = _read("plugins/lock/cards/MediaCard.qml")
        self.assertIn("property var player: MediaService.active", lock_card)

    def test_filter_ui_wired_to_media_and_island_options(self):
        section = _read("plugins/bar/options/BarMediaFilterSection.qml")
        self.assertIn("PersonalizationConfig.barMediaBlockBrowsers", section)
        self.assertIn("PersonalizationConfig.barMediaBlockedPlayers", section)
        self.assertIn("MediaPlayerFilter.isBrowserPlayer", section)
        self.assertIn("MediaService.list", section)

        self.assertIn("BarMediaFilterSection {", _read("plugins/bar/options/MediaOptions.qml"))
        self.assertIn("BarMediaFilterSection {", _read("plugins/bar/options/IslandCoreSection.qml"))
        self.assertIn("IslandCoreSection {", _read("plugins/bar/options/IslandOptions.qml"))
        self.assertIn("IslandCoreSection {", _read("plugins/bar/island/IslandPage.qml"))


class TestMediaClickSurfaceContracts(unittest.TestCase):
    """Left-click opens a rendered surface in both configured popup modes."""

    def test_dock_mode_opens_the_sidebar_media_controls(self):
        media = _read("plugins/bar/widgets/media/Media.qml")
        self.assertIn('readonly property string popupMode: String(BarWidgetDefaults.option("media", root.widgetEntry, "popupMode") || "dock")', media)
        self.assertIn("function toggleMediaSurface(): void", media)
        self.assertIn("ActionGateway.requestSidebarToggleOnScreen(\"quicksettings\", screenName)", media)
        self.assertIn("ActionGateway.requestSidebarToggle(\"quicksettings\")", media)
        self.assertNotIn("GlobalStates.mediaControlsOpen = !GlobalStates.mediaControlsOpen", media)
        defaults = _read("services/bar/BarWidgetDefaults.js")
        self.assertIn('popupMode: "dock"', defaults)
        options = _read("plugins/bar/options/MediaOptions.qml")
        self.assertIn('label: I18n.tr("Sidebar media controls")', options)
        self.assertIn("MediaPlayerCard {", _read("plugins/sidebars/quicksettings/QuickSettingsSidebar.qml"))

    def test_bar_mode_keeps_the_anchored_popup(self):
        media = _read("plugins/bar/widgets/media/Media.qml")
        self.assertIn('if (root.popupMode === "bar") {', media)
        self.assertIn("root.barMediaPopupVisible = !root.barMediaPopupVisible", media)
        self.assertIn("pinnedOpen: root.barMediaPopupVisible", media)
        self.assertIn("BarMediaPopup {", media)
        self.assertIn("root.toggleMediaSurface();", media)


class TestMediaPlayerFilterRuntime(unittest.TestCase):
    """Offscreen QML runtime verification of MediaPlayerFilter.js."""

    def test_offscreen_filter_behavior(self):
        if not QML_RUNNER.exists():
            self.skipTest("qml runtime not available")

        filter_js = SHELL / "commons" / "lib" / "MediaPlayerFilter.js"
        # Exit codes double as the assertion channel: console.log output is
        # not portable across hosts (the Qt 6.12 qml tool swallows it), so
        # check i failing exits with 10 + i.
        checks = [
            ("chrome is a browser player",
             "Filter.isBrowserPlayer(chrome) === true"),
            ("firefox is a browser player",
             "Filter.isBrowserPlayer(firefox) === true"),
            ("zen is a browser player",
             "Filter.isBrowserPlayer(zen) === true"),
            ("citizen is not a browser player",
             "Filter.isBrowserPlayer(citizen) === false"),
            ("spotify is not a browser player",
             "Filter.isBrowserPlayer(spotify) === false"),
            ("falls back to spotify when browsers blocked",
             "(function () { const a = Filter.selectActivePlayer([chrome, spotify], null, true, []); return a !== null && a.identity === 'Spotify'; })() === true"),
            ("all-browser active blocks every player",
             "Filter.selectActivePlayer([chrome, firefox], chrome, true, []) === null"),
            ("custom substring rule blocks chrome",
             "(function () { const a = Filter.selectActivePlayer([chrome, spotify], null, false, ['SPOT']); return a !== null && a.identity === 'Google Chrome'; })() === true"),
            ("blocked list plus browsers block all",
             "Filter.selectActivePlayer([chrome, spotify], null, true, ['spotify']) === null"),
            ("rule key derives from desktopEntry",
             "Filter.playerRuleKey(chrome) === 'google-chrome'"),
            ("stripDbusName normalizes mpv random instance suffix",
             "Filter.stripDbusName('org.mpris.MediaPlayer2.mpv.instance-sLZryXnB') === 'mpv'"),
            ("stripDbusName keeps numeric and underscore instance stripping",
             "Filter.stripDbusName('org.mpris.MediaPlayer2.firefox.instance_1_2') === 'firefox' && Filter.stripDbusName('org.mpris.MediaPlayer2.chromium.instance123') === 'chromium'"),
            ("playerRuleKey falls back to stripped mpv dbus name",
             "Filter.playerRuleKey(mpv) === 'mpv'"),
        ]
        guards = "\n".join(
            f"        if (!({expr})) {{ Qt.exit({10 + i}); return; }}"
            for i, (_label, expr) in enumerate(checks)
        )
        probe = f"""import QtQuick
import "file://{filter_js}" as Filter

Item {{
    Component.onCompleted: {{
        const chrome = {{
            identity: "Google Chrome",
            desktopEntry: "google-chrome",
            dbusName: "org.mpris.MediaPlayer2.chromium.instance123",
            isPlaying: true
        }};
        const firefox = {{
            identity: "Mozilla Firefox",
            desktopEntry: "firefox",
            dbusName: "org.mpris.MediaPlayer2.firefox.instance_1_2",
            isPlaying: false
        }};
        const zen = {{
            identity: "Zen Browser",
            desktopEntry: "app.zen_browser.zen",
            dbusName: "org.mpris.MediaPlayer2.zen.instance99",
            isPlaying: true
        }};
        const citizen = {{
            identity: "Citizen Radio",
            desktopEntry: "citizen-radio",
            dbusName: "org.mpris.MediaPlayer2.citizen",
            isPlaying: true
        }};
        const spotify = {{
            identity: "Spotify",
            desktopEntry: "spotify",
            dbusName: "org.mpris.MediaPlayer2.spotify",
            isPlaying: false
        }};
        const mpv = {{
            identity: "mpv",
            desktopEntry: "",
            dbusName: "org.mpris.MediaPlayer2.mpv.instance-sLZryXnB",
            isPlaying: true
        }};

{guards}
        Qt.exit(0);
    }}
}}
"""
        with tempfile.TemporaryDirectory() as tmp:
            script = Path(tmp) / "probe.qml"
            script.write_text(probe, encoding="utf-8")
            result = subprocess.run(
                [str(QML_RUNNER), str(script)],
                capture_output=True,
                text=True,
                timeout=30,
                env={
                    **os.environ,
                    "QT_QPA_PLATFORM": "offscreen",
                    "LC_ALL": "C.UTF-8",
                },
            )

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        if 10 <= result.returncode < 10 + len(checks):
            self.fail(f"probe exit {result.returncode}: {checks[result.returncode - 10][0]}")


if __name__ == "__main__":
    unittest.main()
