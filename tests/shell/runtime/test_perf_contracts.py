import importlib.util
import re
import subprocess
import unittest

from nyxuri.host.shell_paths import is_qs_rs_bin, resolve_qs_bin
from tests.utils import SHELL_DIR

_EXCLUDED_PARTS = {"references", "vendor", "archive", "__pycache__"}


def _live_qml_files():
    out = []
    for path in sorted(SHELL_DIR.rglob("*.qml")):
        if not path.is_file():
            continue
        if _EXCLUDED_PARTS & set(path.relative_to(SHELL_DIR).parts):
            continue
        out.append(path)
    return out


def _find_matching_brace(text: str, open_pos: int) -> int:
    depth = 0
    in_string = False
    quote_char = ""
    i = open_pos
    while i < len(text):
        ch = text[i]
        if in_string:
            if ch == "\\" and i + 1 < len(text):
                i += 2
                continue
            if ch == quote_char:
                in_string = False
        else:
            if ch == "/" and i + 1 < len(text) and text[i + 1] == "/":
                nl = text.find("\n", i + 2)
                if nl == -1:
                    return -1
                i = nl + 1
                continue
            if ch == "/" and i + 1 < len(text) and text[i + 1] == "*":
                end = text.find("*/", i + 2)
                if end == -1:
                    return -1
                i = end + 2
                continue
            if ch in ("'", '"', "`"):
                in_string = True
                quote_char = ch
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    return i
        i += 1
    return -1


def _strip_comments(text: str) -> str:
    return "\n".join(
        line
        for line in text.splitlines()
        if not line.lstrip().startswith(("//", "/*", "*"))
    )

LAUNCHER = SHELL_DIR / "nyxuri-shell"
CLOCK = SHELL_DIR / "plugins" / "bar" / "island" / "clock" / "ClockContent.qml"
LOCK = SHELL_DIR / "plugins" / "lock" / "components" / "DefaultLockContent.qml"
THEME = SHELL_DIR / "services" / "ThemeService.qml"
LOCK_STATUS = SHELL_DIR / "plugins" / "lock" / "components" / "DefaultLockStatus.qml"
LOCK_ROOT = SHELL_DIR / "plugins" / "lock" / "components" / "DefaultLock.qml"
DI_IDLE = SHELL_DIR / "plugins" / "bar" / "island" / "DiIdle.qml"
STARTUP = SHELL_DIR / "services" / "ShellStartupService.qml"
SIDEBAR_HOST = SHELL_DIR / "plugins" / "sidebars" / "SidebarHostWindow.qml"
DASHBOARD = SHELL_DIR / "plugins" / "sidebars" / "dashboard" / "DashboardSidebar.qml"
QUICKSETTINGS = SHELL_DIR / "plugins" / "sidebars" / "quicksettings" / "QuickSettingsSidebar.qml"


class PerformanceContractTest(unittest.TestCase):
    def test_timezone_env_is_derived_without_spawning_tools(self):
        launcher = LAUNCHER.read_text(encoding="utf-8")
        for token in (
            "prepare_timezone_env() {",
            '[ "${TZ+x}" = "x" ] && return 0',
            "readlink -f /etc/localtime",
            "*/zoneinfo/*",
            "/etc/timezone",
            'export TZ="$zone"',
            'prepare_timezone_env\nexec "${QS_BIN}" -p "${SHELL_DIR}" --no-duplicate "$@"',
        ):
            self.assertIn(token, launcher)
        self.assertNotIn("timedatectl", launcher)
        self.assertGreaterEqual(launcher.count("prepare_timezone_env"), 3)

    def test_clock_date_strings_update_only_when_the_day_or_language_changes(self):
        clock = CLOCK.read_text(encoding="utf-8")
        for token in (
            'property string _dateKey: ""',
            '(d.getMonth() + 1) + "-" + d.getDate() + "|" + I18nService.language',
            "if (dateKey !== root._dateKey)",
            "root._dateKey = dateKey;",
            "root.dateStr = root.formatDate(d);",
            "root.verticalDateParts = root.sideDateParts(d);",
        ):
            self.assertIn(token, clock)
        self.assertEqual(clock.count("root.dateStr = root.formatDate(d);"), 1)
        self.assertEqual(clock.count("root.verticalDateParts = root.sideDateParts(d);"), 1)

    def test_lock_date_is_cached_and_not_reformatted_every_tick(self):
        lock = LOCK.read_text(encoding="utf-8")
        for token in (
            'property string dateText: ""',
            "function refreshDate() {",
            "root._dateKey = key;",
            "root.dateText = date.toLocaleDateString(",
            "text: root.dateText",
            "triggeredOnStart: true",
        ):
            self.assertIn(token, lock)
        self.assertEqual(lock.count("toLocaleDateString("), 1)
        self.assertNotIn("root.now.toLocaleDateString", lock)

    def test_theme_mode_and_scheme_reply_before_palette_regeneration(self):
        theme = THEME.read_text(encoding="utf-8")
        self.assertGreaterEqual(
            theme.count("Qt.callLater(ColorExtractionService.regenerateFromCurrentWallpaper);"), 2)
        self.assertNotIn("        ColorExtractionService.regenerateFromCurrentWallpaper();", theme)

    def test_weather_lease_is_acquired_only_for_visible_weather_consumers(self):
        di_idle = DI_IDLE.read_text(encoding="utf-8")
        for token in (
            "function syncWeatherLease() {",
            'const wanted = diIdleRoot.satellite === "weather";',
            "onSatelliteChanged: diIdleRoot.syncWeatherLease()",
        ):
            self.assertIn(token, di_idle)
        lock_status = LOCK_STATUS.read_text(encoding="utf-8")
        for token in (
            "property bool active: true",
            "function syncWeatherLease() {",
            "if (root.active && weatherLeaseId === \"\")",
            "onActiveChanged: root.syncWeatherLease()",
        ):
            self.assertIn(token, lock_status)
        lock_content = LOCK.read_text(encoding="utf-8")
        self.assertIn("property bool active: true", lock_content)
        self.assertIn("running: root.active", lock_content)
        self.assertIn("active: root.active", lock_content)
        self.assertIn("active: root.lock ? root.lock.locked : false", LOCK_ROOT.read_text(encoding="utf-8"))

    def test_sidebar_roles_and_subviews_are_loaded_lazily(self):
        startup = STARTUP.read_text(encoding="utf-8")
        self.assertIn("property bool postFirstFrame: false", startup)
        self.assertIn("root.postFirstFrame = true", startup)
        host = SIDEBAR_HOST.read_text(encoding="utf-8")
        for token in (
            "readonly property bool panelsPresented: root.anyPanelPresented()",
            "onAnySidebarOpenChanged:",
            "onPanelsPresentedChanged:",
            "root._rolesOpen || root.anySidebarOpen",
            "property bool _postFrameReady: false",
            "readonly property bool postFrameWanted: PersonalizationConfig.keepSidebarsLoaded && ShellStartupService.postFirstFrame && !root._postFrameReady",
            "onPostFrameWantedChanged: root.prewarmAfterFirstFrame()",
            "root.prewarmAfterFirstFrame();",
            "Qt.callLater(() => {",
            "active: root.rolesMounted",
        ):
            self.assertIn(token, host)
        dashboard = DASHBOARD.read_text(encoding="utf-8")
        for token in (
            "readonly property var notificationList: notificationLoader.item",
            "readonly property var toolsPane: toolsLoader.item",
            "active: root.contentRetained && root.isInfoView",
            "active: root.contentRetained && root.isToolsView",
            "sourceComponent: notificationListComponent",
            "sourceComponent: toolsPaneComponent",
            "sourceComponent: weatherComponent",
        ):
            self.assertIn(token, dashboard)
        qs = QUICKSETTINGS.read_text(encoding="utf-8")
        # The unified panel loads once when the sidebar is retained; subviews
        # and the media card ride that lazy root instead of eager components.
        for token in (
            "id: quickSettingsLoader",
            "active: root.contentRetained",
            "sourceComponent: quickSettingsComponent",
            "readonly property var mediaCard: mediaLoader.item",
            "id: mediaLoader",
            "activeTracking: root.mediaVisible",
            "id: subViewLoader",
            "active: root.contentRetained && root.hasSubView",
            "sourceComponent: root.hasSubView ? (root.subViewComponents[root.activeSubView] || null) : null",
        ):
            self.assertIn(token, qs)

    def test_memory_env_configures_jemalloc_and_disables_thp(self):
        launcher = LAUNCHER.read_text(encoding="utf-8")
        for token in (
            "prepare_memory_env() {",
            'if [ -z "${MALLOC_CONF:-}" ] && ! is_qs_rs_bin "${QS_BIN:-}"; then',
            'export MALLOC_CONF="background_thread:true,dirty_decay_ms:1000,muzzy_decay_ms:1000,narenas:2,tcache_max:4096,oversize_threshold:1048576,thp:never"',
        ):
            self.assertIn(token, launcher)
        self.assertGreaterEqual(launcher.count("prepare_memory_env"), 3)

    def test_idle_windows_and_variable_symbols_are_bounded(self):
        popup = (SHELL_DIR / "plugins" / "bar" / "common" / "StyledPopup.qml").read_text(encoding="utf-8")
        self.assertIn("property LazyLoader _clickOutsideBackdrop: LazyLoader {", popup)
        self.assertIn("active: root.wantOpen && root.closeOnOutsideClick", popup)

        symbol = (SHELL_DIR / "ui" / "MaterialSymbol.qml").read_text(encoding="utf-8")
        self.assertNotIn("Number(fill).toFixed(1)", symbol)
        self.assertNotIn("Number(grade).toFixed(1)", symbol)
        self.assertIn("Math.round(Math.max(0, Math.min(1, Number(fill) || 0)) * 2) / 2", symbol)

        viewport = (SHELL_DIR / "services" / "surfaces" / "WallpaperImageViewport.qml").read_text(encoding="utf-8")
        self.assertIn("cache: false", viewport)
        self.assertIn("retainWhileLoading: root.sourceIsImage", viewport)

        hot_corners = (SHELL_DIR / "services" / "surfaces" / "HotCorners.qml").read_text(encoding="utf-8")
        self.assertEqual(hot_corners.count("PanelWindow {"), 1)
        self.assertIn("root.anyCornerEnabled", hot_corners)
        self.assertIn("top: root.hasTopCorner", hot_corners)
        self.assertIn("bottom: root.hasBottomCorner", hot_corners)
        self.assertIn("left: root.hasLeftCorner", hot_corners)
        self.assertIn("right: root.hasRightCorner", hot_corners)

        cfg = (SHELL_DIR / "services" / "PersonalizationConfig.qml").read_text(encoding="utf-8")
        self.assertIn("property bool keepSidebarsLoaded: false", cfg)
        codec = (SHELL_DIR / "services" / "personalization" / "PersonalizationBarCodec.js").read_text(encoding="utf-8")
        self.assertIn("sidebar.keepLoaded === undefined ? false : !!sidebar.keepLoaded", codec)

    def test_large_banner_avatar_and_preview_images_are_decode_bounded(self):
        for path in (
            SHELL_DIR / "plugins" / "settings" / "sections" / "ThemeProfileSection.qml",
            SHELL_DIR / "plugins" / "lock" / "components" / "DefaultLockContent.qml",
            SHELL_DIR / "plugins" / "clipboard" / "components" / "ClipboardPreviewPane.qml",
            SHELL_DIR / "ui" / "NotificationVisual.qml",
            SHELL_DIR / "plugins" / "bar" / "widgets" / "media" / "BarMediaPopup.qml",
        ):
            source = path.read_text(encoding="utf-8")
            self.assertIn("sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))", source, str(path))

    def test_static_perf_ratchets(self):
        layer_true = []
        layer_nonfalse = []
        qt5_compat_files = []
        always_repeat_timers = []
        icon_unbounded = []
        canvases = []
        canvas_no_image_target = []
        images_no_source_size = []
        images_no_async = []
        inline_collapsible = []
        loaders_async = 0
        component_behavior_bound = 0

        for path in _live_qml_files():
            rel = path.relative_to(SHELL_DIR).as_posix()
            text = path.read_text(encoding="utf-8", errors="ignore")
            code = _strip_comments(text)

            if "pragma ComponentBehavior: Bound" in code:
                component_behavior_bound += 1
            if re.search(r"^\s*import\s+Qt5Compat\b", code, re.M):
                qt5_compat_files.append(rel)

            for idx, line in enumerate(text.splitlines(), 1):
                if line.lstrip().startswith(("//", "/*", "*")):
                    continue
                if re.search(r"\blayer\.enabled\s*:\s*true\b", line):
                    layer_true.append(f"{rel}:{idx}")
                layer_match = re.search(r"\blayer\.enabled\s*:\s*([^;\n]+)", line)
                if layer_match and layer_match.group(1).strip() != "false":
                    layer_nonfalse.append(f"{rel}:{idx}")

            for match in re.finditer(r"\bTimer\s*\{", text):
                end = _find_matching_brace(text, match.end() - 1)
                if end == -1:
                    continue
                block = _strip_comments(text[match.end() - 1 : end + 1])
                if re.search(r"\brunning\s*:\s*true\b", block) and re.search(r"\brepeat\s*:\s*true\b", block):
                    line_no = text.count("\n", 0, match.start()) + 1
                    always_repeat_timers.append(f"{rel}:{line_no}")

            for match in re.finditer(r"\bIconImage\s*\{", text):
                end = _find_matching_brace(text, match.end() - 1)
                if end == -1:
                    continue
                block = _strip_comments(text[match.end() - 1 : end + 1])
                if "implicitSize" not in block and "sourceSize" not in block:
                    line_no = text.count("\n", 0, match.start()) + 1
                    icon_unbounded.append(f"{rel}:{line_no}")

            if not rel.startswith("scripts/dev/"):
                for match in re.finditer(r"\bCanvas\s*\{", text):
                    line_start = text.rfind("\n", 0, match.start()) + 1
                    if text[line_start : match.start()].lstrip().startswith(("//", "/*", "*")):
                        continue
                    line_no = text.count("\n", 0, match.start()) + 1
                    canvases.append(f"{rel}:{line_no}")
                    c_end = _find_matching_brace(text, match.end() - 1)
                    if c_end != -1:
                        c_block = _strip_comments(text[match.end() - 1 : c_end + 1])
                        if "renderTarget: Canvas.Image" not in c_block:
                            canvas_no_image_target.append(f"{rel}:{line_no}")

            for match in re.finditer(r"\bImage\s*\{", text):
                end = _find_matching_brace(text, match.end() - 1)
                if end == -1:
                    continue
                block = _strip_comments(text[match.end() - 1 : end + 1])
                line_no = text.count("\n", 0, match.start()) + 1
                if "sourceSize" not in block:
                    images_no_source_size.append(f"{rel}:{line_no}")
                if "asynchronous" not in block:
                    images_no_async.append(f"{rel}:{line_no}")

            for match in re.finditer(r"\bLoader\s*\{", text):
                end = _find_matching_brace(text, match.end() - 1)
                if end == -1:
                    continue
                block = _strip_comments(text[match.end() - 1 : end + 1])
                if re.search(r"\basynchronous\s*:\s*true\b", block):
                    loaders_async += 1

            if rel != "ui/preferences/PreferenceCollapsibleGroup.qml":
                for match in re.finditer(r"\bPreferenceCollapsibleGroup\s*\{", text):
                    end = _find_matching_brace(text, match.end() - 1)
                    if end == -1:
                        continue
                    block = _strip_comments(text[match.end() - 1 : end + 1])
                    if "bodyComponent" not in block:
                        line_no = text.count("\n", 0, match.start()) + 1
                        inline_collapsible.append(f"{rel}:{line_no}")

        self.assertEqual(
            layer_true, [], f"Literal layer.enabled: true reintroduced: {layer_true}"
        )
        self.assertLessEqual(
            len(layer_nonfalse),
            66,
            f"Non-false layer.enabled bindings grew ({len(layer_nonfalse)} > 66): {layer_nonfalse}",
        )
        self.assertEqual(
            qt5_compat_files, [], f"Qt5Compat imports reintroduced: {qt5_compat_files}"
        )
        self.assertLessEqual(
            len(always_repeat_timers),
            1,
            f"Always-running repeating Timers grew ({len(always_repeat_timers)} > 1): {always_repeat_timers}",
        )
        self.assertEqual(
            icon_unbounded, [], f"IconImage missing implicitSize/sourceSize: {icon_unbounded}"
        )
        self.assertLessEqual(
            len(canvases), 10, f"Product Canvas count grew ({len(canvases)} > 10): {canvases}"
        )
        self.assertEqual(
            canvas_no_image_target,
            [],
            f"Product Canvas missing renderTarget: Canvas.Image: {canvas_no_image_target}",
        )
        self.assertEqual(
            images_no_source_size, [], f"Image missing sourceSize: {images_no_source_size}"
        )
        self.assertEqual(
            images_no_async, [], f"Image missing asynchronous: {images_no_async}"
        )
        self.assertEqual(
            inline_collapsible, [], f"PreferenceCollapsibleGroup missing bodyComponent: {inline_collapsible}"
        )
        self.assertGreaterEqual(
            loaders_async, 35, f"Async Loader count regressed ({loaders_async} < 35)"
        )
        self.assertGreaterEqual(
            component_behavior_bound,
            308,
            f"pragma ComponentBehavior: Bound count regressed ({component_behavior_bound} < 308)",
        )

    def test_non_core_singletons_defer_probes_off_startup(self):
        for rel, forbidden in (
            ("services/net/BluetoothPairingAgent.qml", "Component.onCompleted: root.probe()"),
            ("services/media/RecordingService.qml", "Component.onCompleted: root.probeBackend()"),
            ("services/media/AudioRecordingService.qml", "Component.onCompleted: root.probeBackend()"),
            ("services/input/ClipboardService.qml", "Component.onCompleted: clipProcesses.startProbe("),
            ("services/theme/TemplateService.qml", "Component.onCompleted: root.refresh()"),
        ):
            text = (SHELL_DIR / rel).read_text(encoding="utf-8")
            self.assertNotIn(forbidden, text, f"{rel} still runs eager startup probe: {forbidden}")
        for rel in (
            "services/input/ClipboardService.qml",
            "services/shell/ApplicationService.qml",
            "services/theme/TemplateService.qml",
            "plugins/wallpaper/WallpaperService.qml",
        ):
            text = (SHELL_DIR / rel).read_text(encoding="utf-8")
            self.assertIn("ShellStartupService.scheduleBackground(", text, f"{rel} must defer startup scan/probe")

        motion = (SHELL_DIR / "commons" / "M3Motion.qml").read_text(encoding="utf-8")
        self.assertIn("function deferReady(", motion)
        self.assertIn("M3Motion.deferReady(root)", (SHELL_DIR / "ui" / "m3" / "StateLayer.qml").read_text(encoding="utf-8"))
        self.assertIn("M3Motion.deferReady(root)", (SHELL_DIR / "ui" / "m3" / "Surface.qml").read_text(encoding="utf-8"))
        symbol = (SHELL_DIR / "ui" / "MaterialSymbol.qml").read_text(encoding="utf-8")
        self.assertNotIn("pixelSnap", symbol)
        self.assertNotIn("Loader {", symbol)
        styled_text = (SHELL_DIR / "ui" / "StyledText.qml").read_text(encoding="utf-8")
        self.assertNotIn("Loader {", styled_text)

    def test_perf_static_audit_ceilings(self):
        audit_path = SHELL_DIR / "scripts" / "dev" / "inventory" / "perf_static_audit.py"
        spec = importlib.util.spec_from_file_location("perf_static_audit", audit_path)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        totals = mod.audit(SHELL_DIR)["totals"]
        ceilings = {
            "singletons": 108,
            "timers": 195,
            "processes": 92,
            "fileViews": 53,
            "loaders": 141,
            # +1 for shared zero-FBO SDF OuterShadowEffect.qml (replaces filled RectangularShadow underlays).
            "effects": 106,
        }
        for key, limit in ceilings.items():
            self.assertLessEqual(
                totals[key],
                limit,
                f"Static perf ceiling exceeded for {key}: {totals[key]} > {limit}",
            )

    def test_qs_rs_offline_qml_check(self):
        qs_bin = resolve_qs_bin()
        if not qs_bin or not is_qs_rs_bin(qs_bin):
            self.skipTest("qs-rs is not available")
        proc = subprocess.run(
            [qs_bin, "-p", str(SHELL_DIR), "check"],
            capture_output=True,
            text=True,
            timeout=25,
            check=False,
        )
        output = (proc.stdout + "\n" + proc.stderr).strip()
        summary = re.search(r"(\d+)\s+files checked", output)
        self.assertIsNotNone(summary, f"qs-rs check did not report checked file count:\n{output}")
        self.assertGreaterEqual(int(summary.group(1)), 500)
        err_re = re.compile(r"^([^:\s]+):(\d+):(\d+):\s*(.+)$")
        product_errors = []
        for line in output.splitlines():
            m = err_re.match(line.strip())
            if not m:
                continue
            if m.group(1).startswith("scripts/dev/"):
                continue
            product_errors.append(line.strip())
        self.assertEqual(product_errors, [], f"qs-rs offline check found product errors:\n" + "\n".join(product_errors))


if __name__ == "__main__":
    unittest.main()
