#!/usr/bin/env python3
"""Offscreen-render README showcase panels into transparent PNGs.

Renders real shell components under the plain `qml` runtime with
QT_QPA_PLATFORM=offscreen, mirroring the harness pattern from
tests/shell/sidebars/test_sidebars_m3.py: a synthetic import tree provides the
`Quickshell` module (Singleton only), singleton stubs for services that
touch the live session, and the real commons/ui files are symlinked in so
colors, type scales and controls come from the actual source tree.

The media card pulls its track from the running MPRIS session (gdbus), so
the shot shows whatever is playing right now; the clipboard and launcher
probes carry hand-written fake entries.

Output lands in ~/Downloads/nyxuri-shots by default. No user config is
read or written beyond that directory.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

SHELL = Path(__file__).resolve().parents[2]
REPO = SHELL.parent
QML_RUNNER = Path("/usr/lib/qt6/bin/qml")
COMMONS = SHELL / "commons"
UI = SHELL / "ui"
SERVICES = SHELL / "services"
PLUGINS = SHELL / "plugins"

DEFAULT_OUT = Path.home() / "Downloads" / "nyxuri-shots"

# Fonts injected by the real FontService on this machine; the harness
# pins them so text matches the daily-driver look instead of the
# sans-serif fallback default.
UI_FONT = "Sarasa UI J"

SCALE = os.environ.get("NYXURI_SHOTS_SCALE", "2")
GRAB_WARMUP_MS = 2200

MPRIS_DEST = "org.mpris.MediaPlayer2.spotify"
MPRIS_PATH = "/org/mpris/MediaPlayer2"
MPRIS_IFACE = "org.mpris.MediaPlayer2.Player"

GRAB_TAIL = """
    property bool grabbed: false

    // Offscreen windows idle after their first frame, and asynchronous
    // images only reach Image.Ready once a frame uploads them. The first
    // grab forces those frames; the second one captures the settled UI.
    Timer {
        interval: %(warm)d
        running: true
        onTriggered: root.grabToImage(function(result) {})
    }

    Timer {
        interval: %(warm)d + 1200
        running: true
        onTriggered: root.grabToImage(function(result) {
            result.saveToFile(%(out)s);
            Qt.exit(0);
        })
    }
}
"""


def gdbus_get(prop: str) -> str:
    r = subprocess.run(
        [
            "gdbus", "call", "--session",
            f"--dest={MPRIS_DEST}", f"--object-path={MPRIS_PATH}",
            "--method=org.freedesktop.DBus.Properties.Get", MPRIS_IFACE, prop,
        ],
        capture_output=True, text=True, timeout=10,
    )
    return r.stdout if r.returncode == 0 else ""


def _unquote(value: str) -> str:
    """Undo gdbus escaping without corrupting raw UTF-8 bytes."""
    if "\\" not in value:
        return value
    return re.sub(
        r"\\(.)",
        lambda m: {"n": "\n", "t": "\t", "\\": "\\", "'": "'", '"': '"'}.get(m.group(1), m.group(1)),
        value,
    )


def fetch_now_playing(art_dir: Path) -> dict | None:
    """Read the live MPRIS track; None when nothing is playing."""
    meta = gdbus_get("Metadata")
    if not meta or "xesam:title" not in meta:
        return None

    def string(key: str) -> str:
        m = re.search(rf"'{key}':\s*<'((?:[^'\\]|\\.)*)'>", meta)
        return _unquote(m.group(1)) if m else ""

    def length_us() -> float:
        m = re.search(r"'mpris:length':\s*<uint64\s+(\d+)>", meta)
        return float(m.group(1)) / 1e6 if m else 0.0

    artists = re.search(r"'xesam:artist':\s*<\[([^\]]*)\]>", meta)
    artist = ""
    if artists:
        names = re.findall(r"'((?:[^'\\]|\\.)*)'", artists.group(1))
        artist = ", ".join(_unquote(n) for n in names)

    status = gdbus_get("PlaybackStatus")
    position_us = 0.0
    m = re.search(r"int64\s+(\d+)", gdbus_get("Position"))
    if m:
        position_us = float(m.group(1))

    track = {
        "title": string("xesam:title"),
        "artist": artist,
        "album": string("xesam:album"),
        "length": length_us(),
        "position": position_us / 1e6,
        "isPlaying": "Playing" in status,
        "artUrl": string("mpris:artUrl"),
    }

    art = track["artUrl"]
    local = ""
    if art.startswith("file://"):
        local = art[7:]
    elif art.startswith("http"):
        ext = ".jpg" if ".jpg" in art or "jpeg" in art else ".png"
        local = str(art_dir / f"art{ext}")
        dl = subprocess.run(
            ["curl", "-sL", "--max-time", "20", "-o", local, art],
            capture_output=True, timeout=30,
        )
        if dl.returncode != 0 or not Path(local).exists() or Path(local).stat().st_size == 0:
            local = ""
    track["artFile"] = local
    return track


# --- synthetic import tree -------------------------------------------------

COMMONS_SINGLETONS = [
    "Appearance", "Animations", "ColorUtils", "Fonts",
    "M3Palette", "Metrics", "NexusStyle", "Sizes", "Resources",
]
# Non-singleton commons types referenced through the module namespace.
COMMONS_TYPES = ["CoverScheme"]


def ui_type_list() -> list[str]:
    """Register every ui atom, mirroring the production synthetic qmldir.

    Excluded: PopupToolTip and CompositorBlurRegion — both engine-bound,
    both never paint in a still render, both get plain stubs instead."""
    return sorted(p.stem for p in UI.glob("*.qml")
                  if p.stem not in ("PopupToolTip", "CompositorBlurRegion"))


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def symlink(target: Path, link: Path) -> None:
    link.parent.mkdir(parents=True, exist_ok=True)
    link.symlink_to(target.resolve())


def build_harness(root: Path) -> Path:
    imports = root / "imports"
    write(imports / "qs" / "qmldir", "module qs\n")

    # The only Quickshell type the symlinked files touch is Singleton. It is
    # Item-based so object children (Connections etc.) have a default
    # property to land in, like the real one.
    write(imports / "Quickshell" / "qmldir", "module Quickshell\nSingleton 1.0 Singleton.qml\n")
    write(imports / "Quickshell" / "Singleton.qml", "import QtQuick\nItem {}\n")

    # Quickshell.Io / .Wayland: plugins not present outside the quickshell
    # engine. Directory imports compile every file in the probed plugin
    # dirs, so the stubs must carry the member surface those files touch —
    # nothing here is ever instantiated.
    write(imports / "Quickshell" / "Io" / "qmldir",
          "module Quickshell.Io\n"
          "Process 1.0 Process.qml\n"
          "FileView 1.0 FileView.qml\n"
          "StdioCollector 1.0 StdioCollector.qml\n"
          "IpcHandler 1.0 IpcHandler.qml\n")
    write(imports / "Quickshell" / "Io" / "Process.qml",
          "import QtQuick\nItem {\n"
          "  property var command: []\n"
          "  property bool running: false\n"
          "  property int exitCode: -1\n"
          "  property var stdout: null\n"
          "  property var stderr: null\n"
          "  property var environment: null\n"
          "  function signal(s) {}\n"
          "  function kill() {}\n"
          "  function terminate() {}\n"
          "  signal exited(int exitCode)\n}\n")
    write(imports / "Quickshell" / "Io" / "FileView.qml",
          "import QtQuick\nItem {\n"
          "  property string path: \"\"\n"
          "  property string text: \"\"\n"
          "  property bool watchChanges: false\n"
          "  function reload() {}\n"
          "  function waitForWritten() { return false; }\n"
          "  signal fileLoaded()\n}\n")
    write(imports / "Quickshell" / "Io" / "StdioCollector.qml",
          "import QtQuick\nItem {\n"
          "  property string text: \"\"\n"
          "  signal streamFinished()\n"
          "  signal finished()\n}\n")
    write(imports / "Quickshell" / "Io" / "IpcHandler.qml",
          "import QtQuick\nItem {\n"
          "  property string target: \"\"\n"
          "  property var function: null\n}\n")

    write(imports / "Quickshell" / "Wayland" / "qmldir",
          "module Quickshell.Wayland\n"
          "PanelWindow 1.0 PanelWindow.qml\n"
          "WlrLayershell 1.0 WlrLayershell.qml\n"
          "singleton ToplevelManager 1.0 ToplevelManager.qml\n")
    write(imports / "Quickshell" / "Wayland" / "PanelWindow.qml", "import QtQuick\nItem {}\n")
    write(imports / "Quickshell" / "Wayland" / "WlrLayershell.qml",
          "import QtQuick\nItem {\n  property bool enabled: false\n}\n")
    write(imports / "Quickshell" / "Wayland" / "ToplevelManager.qml",
          "pragma Singleton\nimport QtQuick\nItem {\n"
          "  property var toplevels: ({ values: [] })\n"
          "  property var activeToplevel: null\n}\n")

    # commons: real files, real tokens.
    commons = imports / "qs" / "commons"
    lines = ["module qs.commons"]
    for name in COMMONS_SINGLETONS:
        symlink(COMMONS / f"{name}.qml", commons / f"{name}.qml")
        lines.append(f"singleton {name} 1.0 {name}.qml")
    for name in COMMONS_TYPES:
        symlink(COMMONS / f"{name}.qml", commons / f"{name}.qml")
        lines.append(f"{name} 1.0 {name}.qml")
    symlink(COMMONS / "FileUtils.js", commons / "FileUtils.js")
    write(commons / "qmldir", "\n".join(lines) + "\n")

    # i18n passthrough stub: source keys are the English strings.
    write(imports / "qs" / "commons" / "i18n" / "qmldir",
          "module qs.commons.i18n\nsingleton I18n 1.0 I18n.qml\n")
    write(imports / "qs" / "commons" / "i18n" / "I18n.qml",
          "pragma Singleton\nimport QtQuick\nQtObject {\n"
          "  function tr(key) { return key; }\n}\n")

    # ui: real atoms, plus a stub for the one Quickshell-bound popup that
    # never shows in a still render.
    ui_dir = imports / "qs" / "ui"
    lines = ["module qs.ui"]
    for name in ui_type_list():
        symlink(UI / f"{name}.qml", ui_dir / f"{name}.qml")
        lines.append(f"{name} 1.0 {name}.qml")
    write(ui_dir / "PopupToolTip.qml",
          "import QtQuick\nItem {\n"
          "  property string text: \"\"\n"
          "  property bool extraVisibleCondition: false\n}\n")
    lines.append("PopupToolTip 1.0 PopupToolTip.qml")
    write(ui_dir / "CompositorBlurRegion.qml",
          "import QtQuick\nItem {\n"
          "  property var targetWindow: null\n"
          "  property var backgroundItem: null\n"
          "  property var additionalBackgroundItems: []\n"
          "  property bool blurEnabled: false\n"
          "  property var regionObjects: []\n"
          "  function publish() {}\n}\n")
    lines.append("CompositorBlurRegion 1.0 CompositorBlurRegion.qml")
    symlink(UI / "shapes", ui_dir / "shapes")
    write(ui_dir / "qmldir", "\n".join(lines) + "\n")

    # services: stubs for everything that would touch the live session.
    services = imports / "qs" / "services"
    write(services / "qmldir",
          "module qs.services\n"
          "singleton MediaService 1.0 MediaService.qml\n"
          "singleton MprisController 1.0 MprisController.qml\n"
          "singleton VolumeService 1.0 VolumeService.qml\n"
          "singleton ClipboardService 1.0 ClipboardService.qml\n"
          "singleton ApplicationService 1.0 ApplicationService.qml\n"
          "singleton ThemeService 1.0 ThemeService.qml\n"
          "singleton MediaPalette 1.0 MediaPalette.qml\n"
          "singleton StateProjection 1.0 StateProjection.qml\n"
          "singleton PersonalizationConfig 1.0 PersonalizationConfig.qml\n"
          "singleton UiPreferences 1.0 UiPreferences.qml\n"
          "singleton ActionGateway 1.0 ActionGateway.qml\n"
          "singleton SpotlightCatalog 1.0 SpotlightCatalog.qml\n")

    write(services / "StateProjection.qml",
          "pragma Singleton\nimport QtQuick\nItem {\n"
          "  property bool primed: true\n"
          "  function isEnabled(id) { return false; }\n}\n")

    write(services / "MediaService.qml",
          "pragma Singleton\nimport QtQuick\nQtObject {\n"
          "  property var active: null\n"
          "  property real currentPosition: 0\n"
          "  function acquirePositionTracking() {}\n"
          "  function releasePositionTracking() {}\n"
          "  function refreshPosition() {}\n}\n")
    write(services / "MprisController.qml",
          "pragma Singleton\nimport QtQuick\nQtObject {\n"
          "  function previousForPlayer(p) {}\n"
          "  function nextForPlayer(p) {}\n}\n")
    write(services / "VolumeService.qml",
          "pragma Singleton\nimport QtQuick\nQtObject {\n"
          "  property string sinkName: \"\"\n"
          "  property var sink: null\n"
          "  property var outputDevices: []\n"
          "  function nodeIconName(d) { return \"volume_up\"; }\n"
          "  function nodeDisplayName(d) { return String(d && d.name ? d.name : \"\"); }\n"
          "  function isDefaultOutput(d) { return true; }\n"
          "  function setDefaultOutput(d) {}\n}\n")
    write(services / "ClipboardService.qml",
          "pragma Singleton\nimport QtQuick\nItem {\n"
          "  property int detailsRevision: 0\n"
          "  property int revision: 0\n"
          "  property bool canList: true\n"
          "  property bool watcherRunning: true\n"
          "  property var entries: []\n"
          "  property var pins: []\n"
          "  property bool loading: false\n"
          "  property bool actionRunning: false\n"
          "  property bool canRestore: true\n"
          "  property bool canPaste: true\n"
          "  property string lastUndoToken: \"\"\n"
          "  property int historyLimit: 500\n"
          "  property string restoreText: \"\"\n"
          "  property var error: null\n"
          "  property var lastActionError: null\n"
          "  function _buildPinEntry(p) { const o = Object.assign({}, p); o.isPin = true; return o; }\n"
          "  function detail(id) { return null; }\n"
          "  function inspect(id) {}\n"
          "  function releasePriorityInspect() {}\n"
          "  function findEntry(id) { return null; }\n"
          "  function refresh(limit) {}\n"
          "  function cancelPendingInspections() {}\n"
          "  function resolvePasteShortcut() { return \"Ctrl+V\"; }\n"
          "  function restore(id, plain) { return true; }\n"
          "  function togglePin(id) {}\n"
          "  function deleteEntry(id) {}\n"
          "  function undoDelete() {}\n"
          "  function clear(keepPinned) {}\n"
          "  function triggerPasteKeystroke(id, shortcut) {}\n"
          "  signal pinnedChanged()\n"
          "  signal restored(string id)\n"
          "  signal deleted(string id)\n"
          "  signal cleared()\n"
          "  signal actionFailed(string action, string id, int code, string message)\n"
          "}\n")
    write(services / "ApplicationService.qml",
          "pragma Singleton\nimport QtQuick\nQtObject {\n"
          "  function iconSource(name) { return String(name || \"\"); }\n"
          "  function spaceApplication() {}\n"
          "  function smallSpaceApplication() {}\n}\n")
    write(services / "ThemeService.qml",
          "pragma Singleton\nimport QtQuick\nQtObject {\n"
          "  function resolveFileIcons(candidates) { return []; }\n}\n")
    write(services / "MediaPalette.qml",
          "pragma Singleton\nimport QtQuick\nItem {\n"
          "  property color primary: \"transparent\"\n"
          "  function extract(url, fallback) {}\n}\n")
    write(services / "PersonalizationConfig.qml",
          "pragma Singleton\nimport QtQuick\nItem {\n"
          "  property real shellBackgroundOpacity: 1\n"
          "  property real spotlightOpacity: -1\n"
          "  property int spotlightGridColumns: 5\n"
          "  property int spotlightIconSize: 56\n"
          "  property bool spotlightBlurEnabled: false\n}\n")
    write(services / "UiPreferences.qml",
          "pragma Singleton\nimport QtQuick\nItem {\n"
          "  property string spotlightAppStyle: \"list\"\n"
          "  property string spotlightClipboardStyle: \"notes\"\n"
          "  function setSpotlightClipboardStyle(style) {}\n}\n")
    write(services / "ActionGateway.qml",
          "pragma Singleton\nimport QtQuick\nItem {\n"
          "  property var clipboardHost: null\n"
          "  function requestSettingsOpen() {}\n"
          "  function requestSettingsSearch(id) {}\n}\n")
    write(services / "SpotlightCatalog.qml",
          "pragma Singleton\nimport QtQuick\nItem {\n"
          "  function commandTitle(id) { return \"\"; }\n"
          "  function title(id) { return \"\"; }\n"
          "  function execute(id) {}\n}\n")
    # Repo-mirrored commons for the plugin cases: plugin files reach it via
    # ../../commons (from plugins/<name>/) and ../commons (from plugins/).
    symlink(COMMONS, root / "commons")
    symlink(COMMONS, root / "plugins" / "commons")
    return imports


# --- probes ---------------------------------------------------------------

def q_array(items: list[str]) -> str:
    return "[\n" + ",\n".join(items) + "\n]"


CLIPBOARD_ENTRIES = q_array([
    # Pinned note — tertiary container card.
    '{"id":"e1","payloadKind":"text","textSubtype":"plain","isPin":true,'
    '"preview":"Nyxuri deploy notes:\\n- __custom__ files survive updates\\n- forms switch in one command","byteSize":96}',
    # Link card — domain badge.
    '{"id":"e2","payloadKind":"text","textSubtype":"link",'
    '"preview":"https://nyxuri.pages.dev/docs/forms","byteSize":43}',
    # Code card.
    '{"id":"e3","payloadKind":"text","textSubtype":"code","lineCount":12,'
    '"preview":"def atomic_replace_item(src, dst):\\n    tmp = dst.with_suffix(\\".tmp\\")\\n    shutil.copy2(src, tmp)\\n    os.replace(tmp, dst)","byteSize":118}',
    # Color card — the default Monet primary itself.
    '{"id":"e4","payloadKind":"text","textSubtype":"plain","colorHex":"#88d0ec","byteSize":8}',
    # Plain text — selected card.
    '{"id":"e6","payloadKind":"text","textSubtype":"plain",'
    '"preview":"ゆっくりしていってね！","byteSize":30}',
    # File card.
    '{"id":"e7","payloadKind":"file","fileCount":1,"files":[{"name":"monitor.kdl"}],"byteSize":1126}',
])

CLIPBOARD_PROBE = """\
import QtQuick
import qs.commons
import "." as Clipboard

Item {
    id: root

    width: %(width)d
    height: %(height)d

    Component.onCompleted: {
        Fonts.ui = "%(font)s";
        Fonts.mono = "%(font)s";
    }

    Clipboard.ClipboardMasonryView {
        anchors.fill: parent
        entries: %(entries)s
        currentIndex: 5
    }
__TAIL__
"""


def media_card_clone(case: Path) -> None:
    """Copy the real card with the two layer hooks that depend on
    MultiEffect disabled: MultiEffect shaders render nothing under the
    offscreen EGL context (verified against GL and software backends).
    Everything else — layout, tokens, controls, artwork backdrop, scrim —
    comes from the real component. Corners are re-rounded when post-
    processing the PNG."""
    src = (PLUGINS / "sidebars" / "quicksettings" / "MediaPlayerCard.qml").read_text(encoding="utf-8")
    patched = src.replace(
        "layer.enabled: coverImage.opacity > 0",
        "layer.enabled: false",
    ).replace(
        "                layer.enabled: true\n"
        "                layer.effect: MultiEffect {\n"
        "                    autoPaddingEnabled: false\n"
        "                    blurEnabled: true\n",
        "                layer.enabled: false\n"
        "                layer.effect: MultiEffect {\n"
        "                    autoPaddingEnabled: false\n"
        "                    blurEnabled: true\n",
    )
    if patched == src:
        raise RuntimeError("MediaPlayerCard.qml: layer hooks not found for patching")
    (case / "MediaPlayerCard.qml").write_text(patched, encoding="utf-8")
    for name in ("MediaSeekBar.qml", "SquigglyProgress.qml"):
        symlink(PLUGINS / "sidebars" / "quicksettings" / name, case / name)


def media_probe(track: dict) -> str:
    art = ("file://" + track["artFile"]) if track.get("artFile") else ""
    data = {
        "isPlaying": bool(track["isPlaying"]),
        "canControl": True,
        "canGoPrevious": True,
        "canGoNext": True,
        "canSeek": track["length"] > 0,
        "canTogglePlaying": True,
        "length": round(track["length"], 3),
        "position": round(track["position"], 3),
        "trackArtUrl": art,
        "trackTitle": track["title"],
        "trackArtist": track["artist"],
        "identity": "Spotify",
    }
    body = """\
import QtQuick
import qs.commons
import qs.services
import "." as QuickSettings

Item {
    id: root

    width: 540
    height: 184

    Component.onCompleted: {
        Fonts.ui = "%(font)s";
        Fonts.mono = "%(font)s";
        MediaService.active = %(track)s;
        MediaService.currentPosition = %(track)s.position;
    }

    QuickSettings.MediaPlayerCard {
        anchors.fill: parent
        activeTracking: true
    }
__TAIL__
"""
    return body % {
        "font": UI_FONT,
        "track": json.dumps(data, ensure_ascii=False),
    }


def find_app_icon(names: list[str]) -> str:
    roots = [
        Path("/usr/share/icons/hicolor"),
        Path("/usr/share/icons/WhiteSur"),
        Path("/usr/share/pixmaps"),
    ]
    sizes = ["256x256", "128x128", "512x512", "64x64", "scalable"]
    for name in names:
        for root in roots:
            if not root.exists():
                continue
            for size in sizes:
                for ext in (".png", ".svg"):
                    candidate = root / size / "apps" / f"{name}{ext}"
                    if candidate.exists():
                        return "file://" + str(candidate)
            direct = root / f"{name}.png"
            if direct.exists():
                return "file://" + str(direct)
    return ""


LAUNCHER_PROBE = """\
import QtQuick
import qs.commons
import "file://%(plugin_dir)s/views" as Launcher

Rectangle {
    id: root

    width: %(width)d
    height: rows.implicitHeight + %(pad)d * 2
    radius: NexusStyle.rounding.extraLarge
    color: Appearance.colors.colLayer0Base
    border.width: 1
    border.color: Appearance.colors.colLayer0Border

    Component.onCompleted: {
        Fonts.ui = "%(font)s";
        Fonts.mono = "%(font)s";
    }

    Column {
        id: rows

        x: %(pad)d
        y: %(pad)d
        width: parent.width - %(pad)d * 2
        spacing: 2

        Repeater {
            model: %(rows)s

            Launcher.ExpressiveListItem {
                width: rows.width
                selected: index === %(selected)d
                unifiedSearch: true
                hoverEnabled: false
            }
        }
    }
__TAIL__
"""


def build_launcher_rows() -> tuple[list[dict], int]:
    rows = [
        {
            "name": "Spotify",
            "subtitle": "Now playing · desktop app",
            "icon": find_app_icon(["spotify-launcher", "spotify-client", "spotify"]),
            "appObject": {"id": "spotify-launcher"},
        },
        {
            "name": "Steam",
            "subtitle": "Game launcher",
            "icon": find_app_icon(["steam"]),
        },
        {
            "name": "Kitty",
            "subtitle": "Terminal emulator",
            "icon": find_app_icon(["kitty"]),
        },
        {
            "title": "Display & Monitors",
            "subtitle": "Scale, layout and night light",
            "symbol": "settings",
            "provider": "settings",
        },
    ]
    for row in rows:
        if not row.get("icon"):
            row.pop("icon", None)
    selected = 0 if rows[0].get("icon") else 2
    return rows, selected


def run_probe(base: Path, probe_path: Path, out: Path) -> bool:
    env = {
        **os.environ,
        "QT_QPA_PLATFORM": "offscreen",
        # GL offscreen renders the real scene graph (blur, layer effects,
        # async images); software remains as an opt-out via env.
        "QT_SCALE_FACTOR": SCALE,
        "QML_IMPORT_PATH": str(base / "imports"),
        "QML2_IMPORT_PATH": str(base / "imports"),
        "XDG_CACHE_HOME": str(base / "cache"),
        "LC_ALL": "C.UTF-8",
    }
    backend = os.environ.get("NYXURI_SHOTS_BACKEND", "")
    if backend:
        env["QT_QUICK_BACKEND"] = backend
    else:
        env.pop("QT_QUICK_BACKEND", None)
    r = subprocess.run(
        # --desktop: the offscreen default GL variant leaves MultiEffect
        # shaders rendering nothing; forcing desktop GL makes layer effects
        # render exactly as on the live desktop.
        [str(QML_RUNNER), "--desktop", str(probe_path)],
        capture_output=True, text=True, timeout=120, cwd=str(base),
        env=env,
    )
    if r.returncode != 0 or not out.exists():
        print(f"  probe failed ({r.returncode}): {probe_path.name}", file=sys.stderr)
        for stream in (r.stdout, r.stderr):
            if stream.strip():
                print(stream.strip()[:2500], file=sys.stderr)
        return False
    return True


def _png_decode(path: Path) -> dict:
    """Decode an 8-bit non-interlaced PNG into RGBA rows plus chunk list."""
    data = path.read_bytes()

    chunks = []
    offset = 8
    while offset + 12 <= len(data):
        length = int.from_bytes(data[offset:offset + 4], "big")
        ctype = data[offset + 4:offset + 8]
        payload = data[offset + 8:offset + 8 + length]
        chunks.append((ctype, payload))
        offset += 12 + length

    ihdr = next(p for c, p in chunks if c == b"IHDR")
    width = int.from_bytes(ihdr[0:4], "big")
    height = int.from_bytes(ihdr[4:8], "big")
    depth, color, interlace = ihdr[8], ihdr[9], ihdr[12]
    if depth != 8 or color not in (2, 6) or interlace != 0:
        raise ValueError(f"unsupported PNG format (depth={depth}, color={color})")
    channels = 3 if color == 2 else 4

    idat = b"".join(p for c, p in chunks if c == b"IDAT")
    raw = zlib.decompress(idat)

    stride = width * channels
    prev = bytearray(stride)
    rows: list[bytes] = []
    pos = 0
    for _ in range(height):
        ftype = raw[pos]
        line = bytearray(raw[pos + 1:pos + 1 + stride])
        pos += 1 + stride
        if ftype == 1:  # Sub
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 0xFF
        elif ftype == 2:  # Up
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif ftype == 3:  # Average
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif ftype == 4:  # Paeth
            for i in range(stride):
                a = line[i - channels] if i >= channels else 0
                b = prev[i]
                c = prev[i - channels] if i >= channels else 0
                pp = a + b - c
                pa, pb, pc = abs(pp - a), abs(pp - b), abs(pp - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 0xFF
        prev = line
        if channels == 3:
            rgba = bytearray(width * 4)
            for x in range(width):
                rgba[x * 4:x * 4 + 3] = line[x * 3:x * 3 + 3]
                rgba[x * 4 + 3] = 0xFF
            line = rgba
        rows.append(bytes(line))
    return {"chunks": chunks, "width": width, "height": height, "rows": rows}


def _png_encode(path: Path, img: dict, rows: list[bytes], width: int, height: int) -> None:
    """Write RGBA rows back as an 8-bit RGBA PNG (adaptive row filtering)."""
    stride = width * 4
    bpp = 4

    def filtered(kind: int) -> bytes:
        if kind == 0:
            return b"".join(b"\x00" + row for row in rows)
        parts = []
        prev_row = bytes(stride)
        for row in rows:
            if kind == 1:  # Sub
                enc = bytearray(row)
                for i in range(stride - 1, bpp - 1, -1):
                    enc[i] = (enc[i] - enc[i - bpp]) & 0xFF
                out_row = bytearray(b"\x01") + enc
            elif kind == 2:  # Up
                out_row = bytearray(b"\x02") + bytearray((row[i] - prev_row[i]) & 0xFF for i in range(stride))
            else:  # Paeth
                out_row = bytearray(b"\x04")
                for i in range(stride):
                    a = row[i - bpp] if i >= bpp else 0
                    b = prev_row[i]
                    c = prev_row[i - bpp] if i >= bpp else 0
                    pp = a + b - c
                    pa, pb, pc = abs(pp - a), abs(pp - b), abs(pp - c)
                    pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                    out_row.append((row[i] - pr) & 0xFF)
            parts.append(bytes(out_row))
            prev_row = row
        return b"".join(parts)

    out = min((zlib.compress(filtered(kind), 9) for kind in (0, 1, 2, 4)), key=len)
    out_crc = struct.pack(">I", zlib.crc32(b"IDAT" + out) & 0xFFFFFFFF)
    new_idat = struct.pack(">I", len(out)) + b"IDAT" + out + out_crc

    ihdr_payload = bytearray(next(p for c, p in img["chunks"] if c == b"IHDR"))
    ihdr_payload[0:4] = width.to_bytes(4, "big")
    ihdr_payload[4:8] = height.to_bytes(4, "big")
    ihdr_payload[9] = 6  # RGBA
    new_ihdr = (struct.pack(">I", 13) + b"IHDR" + bytes(ihdr_payload)
                + struct.pack(">I", zlib.crc32(b"IHDR" + bytes(ihdr_payload)) & 0xFFFFFFFF))

    signature = path.read_bytes()[:8]
    parts = [signature, new_ihdr]
    tail = []
    for ctype, payload in img["chunks"]:
        if ctype in (b"IDAT", b"IHDR"):
            continue
        piece = (struct.pack(">I", len(payload)) + ctype + payload
                 + struct.pack(">I", zlib.crc32(ctype + payload) & 0xFFFFFFFF))
        if ctype == b"IEND":
            tail.append(piece)
        else:
            parts.append(piece)
    parts.append(new_idat)
    parts.extend(tail)
    path.write_bytes(b"".join(parts))


def crop_png(path: Path, x: int, y: int, w: int, h: int) -> None:
    img = _png_decode(path)
    src_w = img["width"]
    rows = [row[x * 4:x * 4 + w * 4] for row in img["rows"][y:y + h]]
    _png_encode(path, img, rows, w, h)


def round_png_corners(path: Path, radius: int) -> None:
    """Zero the alpha outside a rounded rectangle, in place."""
    img = _png_decode(path)
    width, height = img["width"], img["height"]
    rows = list(img["rows"])

    def inside(x: int, y: int) -> bool:
        cx = min(max(x, radius), width - radius)
        cy = min(max(y, radius), height - radius)
        return (x - cx) ** 2 + (y - cy) ** 2 <= radius * radius

    for y in list(range(0, radius)) + list(range(height - radius, height)):
        row = bytearray(rows[y])
        for x in range(width):
            if not inside(x, y):
                row[x * 4 + 3] = 0
        rows[y] = bytes(row)
    _png_encode(path, img, rows, width, height)


def downscale_2x(path: Path) -> None:
    """Box-average a 2x RGBA PNG down to 1x, in place.

    Photographic content (album art) barely benefits from retina sharpness
    in a README table cell, but costs the most bytes. Rendering still
    happens at 2x so Qt's rasterizer anti-aliases text properly.
    """
    img = _png_decode(path)
    width, height, rows = img["width"], img["height"], img["rows"]
    if width % 2 or height % 2:
        print(f"  skip downscale ({path.name}): odd dimensions", file=sys.stderr)
        return

    small_w, small_h = width // 2, height // 2
    small_rows: list[bytes] = []
    for y in range(small_h):
        top, bottom = rows[y * 2], rows[y * 2 + 1]
        out = bytearray(small_w * 4)
        for x in range(small_w):
            o = x * 4
            for k in range(4):
                s = top[o * 2 + k] + top[o * 2 + 4 + k] + bottom[o * 2 + k] + bottom[o * 2 + 4 + k]
                out[o + k] = (s + 2) // 4
        small_rows.append(bytes(out))
    _png_encode(path, img, small_rows, small_w, small_h)



def finalize(path: Path, radius: int = 0, crop: tuple | None = None, downscale: bool = False) -> None:
    if crop:
        crop_png(path, *crop)
    if radius:
        round_png_corners(path, radius)
    if downscale:
        downscale_2x(path)
    if shutil.which("optipng"):
        subprocess.run(["optipng", "-quiet", str(path)], capture_output=True)


def render(base: Path, name: str, body: str, out: Path, setup=None) -> bool:
    tail = GRAB_TAIL % {"warm": GRAB_WARMUP_MS, "out": json.dumps(str(out))}
    case = base / "plugins" / name
    case.mkdir(parents=True, exist_ok=True)
    if setup:
        setup(case)
    probe = case / f"{name}.qml"
    probe.write_text(body.replace("__TAIL__", tail), encoding="utf-8")
    return run_probe(base, probe, out)


# --- full-window cases -----------------------------------------------------

CLIPBOARD_PATCHES = [
    # PanelWindow shell -> plain Item: attached layer-shell properties have
    # no meaning outside the quickshell engine and cannot be faked in pure
    # QML, so the window dressing is stripped while the entire panel UI
    # (search pill, category chips, masonry, menus, snackbar) stays real.
    ("PanelWindow {", "Item {"),
    ("""
    visible: false
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "nyxuri-shell-clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (root.windowPhase === "hidden" || root.windowPhase === "closing") ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
""", "\n"),
]


def clipboard_case(case: Path) -> None:
    """Mirror the clipboard plugin: real siblings + the shell-stripped window."""
    src = (PLUGINS / "clipboard" / "ClipboardWindow.qml").read_text(encoding="utf-8")
    for old, new in CLIPBOARD_PATCHES:
        if old not in src:
            raise RuntimeError("ClipboardWindow.qml: expected fragment not found for patching")
        src = src.replace(old, new)
    (case / "ClipboardWindow.qml").write_text(src, encoding="utf-8")

    for name in ("ClipboardMasonryView.qml", "ClipboardNoteCard.qml",
                 "ClipboardItemCard.qml", "ClipboardPreviewPane.qml",
                 "ClipboardHeaderBar.qml", "ClipboardCategoryBar.qml",
                 "ClipboardEntryList.qml", "ClipboardEmptyState.qml",
                 "ClipboardQuickPreview.qml", "ClipboardActionMenu.qml",
                 "ClipboardActionToast.qml", "ClipboardUndoSnackbar.qml",
                 "ClipboardView.js", "ClipboardKeys.js"):
        symlink(PLUGINS / "clipboard" / name, case / name)
    symlink(SERVICES / "ClipboardParser.js", case.parent.parent / "services" / "ClipboardParser.js")


def launcher_case(case: Path) -> None:
    """Selective launcher mirror: the visible bar + results panel chain,
    with an explicit qmldir so the plugin-root singletons register.
    MultiEffect renders nothing under offscreen EGL, so both panelSurface
    and SpotlightModeMorphSurface bypass MultiEffect and show their base
    surfaces directly."""
    for name in ("SpotlightSearchBar.qml",
                 "SpotlightStyle.qml",
                 "SpotlightAppDrag.qml", "SpotlightSearchService.qml",
                 "FileSearchService.qml", "LauncherState.qml"):
        symlink(PLUGINS / "launcher" / name, case / name)

    panel_src = (PLUGINS / "launcher" / "SpotlightResultsPanel.qml").read_text(encoding="utf-8")
    panel_hook = "        visible: false\n    }\n\n    MultiEffect {"
    if panel_hook not in panel_src:
        raise RuntimeError("SpotlightResultsPanel.qml: panelSurface hook not found for patching")
    (case / "SpotlightResultsPanel.qml").write_text(
        panel_src.replace(panel_hook, "        visible: true\n    }\n\n    MultiEffect {\n        visible: false", 1),
        encoding="utf-8",
    )

    morph_src = (PLUGINS / "launcher" / "SpotlightModeMorphSurface.qml").read_text(encoding="utf-8")
    morph_hook = "    MultiEffect {\n        anchors.fill: surfaceSource"
    if morph_hook not in morph_src:
        raise RuntimeError("SpotlightModeMorphSurface.qml: surface hook not found for patching")
    pill_fallback = (
        "    Rectangle {\n"
        "        x: root.mainLeft\n"
        "        y: root.shapeCenterY - root.shapeHeight / 2\n"
        "        width: root.mainWidth\n"
        "        height: root.shapeHeight\n"
        "        radius: root.shapeHeight / 2\n"
        "        color: root.surfaceColor\n"
        "    }\n\n"
        "    MultiEffect {\n"
        "        visible: false\n"
        "        anchors.fill: surfaceSource"
    )
    (case / "SpotlightModeMorphSurface.qml").write_text(
        morph_src.replace(morph_hook, pill_fallback, 1), encoding="utf-8"
    )

    symlink(PLUGINS / "launcher" / "views", case / "views")
    symlink(PLUGINS / "launcher" / "shaders", case / "shaders")
    write(case / "qmldir",
          "singleton FileSearchService 1.0 FileSearchService.qml\n"
          "singleton SpotlightSearchService 1.0 SpotlightSearchService.qml\n"
          "singleton LauncherState 1.0 LauncherState.qml\n"
          "SpotlightSearchBar 1.0 SpotlightSearchBar.qml\n"
          "SpotlightResultsPanel 1.0 SpotlightResultsPanel.qml\n"
          "SpotlightStyle 1.0 SpotlightStyle.qml\n"
          "SpotlightModeMorphSurface 1.0 SpotlightModeMorphSurface.qml\n"
          "SpotlightAppDrag 1.0 SpotlightAppDrag.qml\n")


CLIPBOARD_PROBE = """import QtQuick
import qs.commons
import qs.services
import "." as Clipboard

Item {
    id: root

    // Window-size stage: the panel centers itself inside this frame
    // (panelWidth 880 x panelMaxHeight 610 in staggered notes mode); the
    // scrim margin is cropped away when post-processing the PNG.
    width: 928
    height: 540

    Component.onCompleted: {
        Fonts.ui = "%(font)s";
        Fonts.mono = "%(font)s";
        ClipboardService.entries = %(entries)s;
        ClipboardService.pins = %(pins)s;
        win.revealProgress = 1;
        win.windowPhase = "open";
        win.rebuildFiltered();
    }

    // Qt emits entriesChanged before dependent var-bindings re-evaluate, so
    // the first rebuildFiltered lays out against a stale masonry cache; the
    // second pass sees the settled array and positions every card.
    Timer {
        interval: 150
        running: true
        onTriggered: win.rebuildFiltered()
    }

    Clipboard.ClipboardWindow {
        id: win

        anchors.fill: parent
    }
__TAIL__
"""

LAUNCHER_PROBE = """import QtQuick
import qs.commons
import qs.services
import "." as Spotlight

Item {
    id: root

    // Same composition as LauncherWindow: search-width stage + bleed holding
    // the real search bar with the real results panel docked below it.
    width: style.searchWidth + style.effectBleed * 2
    height: bar.height + style.resultGap + panel.height

    Component.onCompleted: {
        Fonts.ui = "%(font)s";
        Fonts.mono = "%(font)s";
    }

    Spotlight.SpotlightStyle {
        id: style
    }

    Spotlight.SpotlightSearchBar {
        id: bar

        width: parent.width
        anchors.top: parent.top
        style: style
        mode: "search"
        modeRailExpanded: false
        modeFocusIndex: -1
        railProgress: 0
        webProgress: 0
        text: %(query)s
        requestedMainWidth: style.searchWidth
    }

    Spotlight.SpotlightResultsPanel {
        id: panel

        anchors.top: bar.bottom
        anchors.topMargin: style.resultGap
        anchors.horizontalCenter: parent.horizontalCenter
        targetWidth: bar.requestedMainWidth
        width: targetWidth
        style: style
        mode: "search"
        enabled: true
        appsLayout: "list"
        expanded: true
        animationsEnabled: true
        query: %(query)s
        results: %(rows)s
        selectedIndex: 0
        controlHeld: false
        searchError: ""
        fileState: "idle"
        fileError: ""
        loading: false
        providerAvailable: true
        providerError: ""
        wallpaperModel: null
        wallpaperHasMore: false
    }
__TAIL__
"""

CROP_CLIPBOARD = (56, 56, 1744, 968)  # centered 872x484 panel at 2x


def main() -> int:
    if not QML_RUNNER.exists():
        print("qml runtime not available", file=sys.stderr)
        return 1

    out_dir = DEFAULT_OUT
    if len(sys.argv) > 2 and sys.argv[1] == "-o":
        out_dir = Path(sys.argv[2])
    out_dir.mkdir(parents=True, exist_ok=True)

    failures = 0
    with tempfile.TemporaryDirectory(prefix="nyxuri-shots-") as tmp:
        base = Path(tmp)
        build_harness(base)
        art_dir = base / "art"
        art_dir.mkdir()

        # -- media --------------------------------------------------------
        track = fetch_now_playing(art_dir)
        if track:
            title = f"{track['title']} — {track['artist']}"
            state = "playing" if track["isPlaying"] else "paused"
            art_state = "with art" if track.get("artFile") else "no art"
            print(f"rendering media-card.png ... ({title}, {state}, {art_state})")
            if not render(base, "media", media_probe(track), out_dir / "media-card.png",
                          setup=media_card_clone):
                failures += 1
        else:
            print("skipping media-card.png: no MPRIS player reporting metadata", file=sys.stderr)

        # -- clipboard (full staggered-notes popup) ------------------------
        print("rendering clipboard-masonry.png ...")
        case_dir = base / "plugins" / "clipboard"
        if not render(base, "clipboard", CLIPBOARD_PROBE % {
            "plugin_dir": case_dir,
            "font": UI_FONT,
            "entries": CLIPBOARD_ENTRIES,
            "pins": '[{"id":"p0","payloadKind":"text","textSubtype":"plain","preview":"nyxuri-shell --ipc unit reload","byteSize":38}]',
        }, out_dir / "clipboard-masonry.png", setup=clipboard_case):
            failures += 1

        # -- launcher (full search bar + results panel) --------------------
        print("rendering launcher-cards.png ...")
        rows, _selected = build_launcher_rows()
        if not render(base, "launcher", LAUNCHER_PROBE % {
            "plugin_dir": base / "plugins" / "launcher",
            "font": UI_FONT,
            "query": json.dumps("spot"),
            "rows": json.dumps(rows, ensure_ascii=False),
        }, out_dir / "launcher-cards.png", setup=launcher_case):
            failures += 1

    print()
    corner_radius = 28 * int(SCALE)  # NexusStyle.rounding.extraLarge
    post = {
        "clipboard-masonry.png": {"radius": corner_radius, "crop": CROP_CLIPBOARD},
        "media-card.png": {"radius": corner_radius, "downscale": True},
        "launcher-cards.png": {"radius": 0, "downscale": True},
    }
    for name, options in post.items():
        path = out_dir / name
        if path.exists():
            finalize(path, **options)
            print(f"  {name}: {path.stat().st_size / 1024:.0f} KB -> {path}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
