"""Zero-side-effect developer preview mode for Nyxuri TUI screens & OOBE flows.

Runs completely lock-free in memory with realistic mock fixtures: never writes
state.json or ~/.config, never calls sudo/pacman/git. Supports:
  - `nyxuri preview` (interactive PreviewHubScreen)
  - `nyxuri preview <scene>` (oobe, wizard, wizard:1/2/3, shell, shell:fallback/ready/error,
    sync, overview, task, confirm, confirm:danger, checklist, password, loading)
  - `python3 -m nyxuri.tui --preview [scene]`
"""

from __future__ import annotations

import time
from typing import Any, Callable, Dict, List, Optional, Tuple

from textual.app import ComposeResult
from textual.binding import Binding, BindingsMap
from textual.containers import Vertical
from textual.content import Content
from textual.screen import Screen
from textual.widgets import OptionList, Static

from nyxuri.system.ask import CheckboxEntry
from nyxuri.system.compositors import Compositor
from nyxuri.system.i18n import get_lang, msg, set_lang, text
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.app import CANCEL, NyxuriApp
from nyxuri.tui.checklist_modal import ChecklistScreen
from nyxuri.tui.modals import ConfirmScreen, LoadingScreen, PasswordPromptScreen
from nyxuri.tui.overview_pane import OverviewPane
from nyxuri.tui.shell_modal import ShellModal
from nyxuri.tui.sync_screen import ConfigSyncScreen
from nyxuri.tui.task_screen import TaskScreen
from nyxuri.tui.theme import Wordmark, plain
from nyxuri.tui.welcome import WelcomeScreen
from nyxuri.tui.widgets import SpineList, ToastFooter
from nyxuri.tui.wizard import SetupWizardScreen
from nyxuri.tui.wizard_model import ComponentMeta, WizardPreflight, WizardState

SCENARIOS: Tuple[str, ...] = ("quickshell-fallback", "qs-rs-ready", "fresh-machine")

SCENES: Tuple[Tuple[str, str], ...] = (
    ("oobe", "tui_prev_scene_oobe"),
    ("wizard:1", "tui_prev_scene_wiz1"),
    ("wizard:2", "tui_prev_scene_wiz2"),
    ("wizard:3", "tui_prev_scene_wiz3"),
    ("shell:fallback", "tui_prev_scene_shell_fb"),
    ("shell:ready", "tui_prev_scene_shell_ok"),
    ("shell:error", "tui_prev_scene_shell_err"),
    ("sync", "tui_prev_scene_sync"),
    ("overview", "tui_prev_scene_overview"),
    ("task", "tui_prev_scene_task"),
    ("modals", "tui_prev_scene_modals"),
)


def _mock_wms(scenario: str) -> Tuple[List[Compositor], Dict[str, str], Dict[str, str], Dict[str, Tuple[str, ...]]]:
    wms = [
        Compositor(id="umbriel", display_name="Umbriel", reload_argv=(), portal_conf="umbriel-portals.conf", main=True, start_cmd="umbriel"),
        Compositor(id="niri", display_name="Niri", reload_argv=(), portal_conf="niri-portals.conf", start_cmd="niri-session"),
        Compositor(id="mango", display_name="Mango WM", reload_argv=(), portal_conf="mango-portals.conf", support="community", optional=True),
    ]
    is_fresh = scenario == "fresh-machine"
    st_missing = plain(msg("missing")).strip("[]")
    st_running = plain(msg("running")).strip("[]")
    st_installed = plain(msg("installed")).strip("[]")
    states = {
        "umbriel": st_missing if is_fresh else st_running,
        "niri": st_missing if is_fresh else st_installed,
        "mango": st_missing,
    }
    summaries = {
        "umbriel": text(
            "主力平铺合成器（原生滚动布局、托管模糊与 JSON-lines IPC）",
            "Primary tiling compositor (scrolling layout, managed blur, JSON-lines IPC)",
        ),
        "niri": text(
            "平铺 Wayland 合成器（官方支持）",
            "Tiling Wayland compositor (officially supported)",
        ),
        "mango": text(
            "社区玩具，试验性轻量合成器（联动还在磨合）",
            "Community toy, experimental lightweight compositor",
        ),
    }
    pkgs = {
        "umbriel": ("umbriel", "xdg-desktop-portal-umbriel"),
        "niri": ("niri",),
        "mango": ("mangowm",),
    }
    return wms, states, summaries, pkgs


def build_mock_wizard(scenario: str) -> Tuple[WizardState, WizardPreflight]:
    wms, wm_states, wm_sums, wm_pkgs = _mock_wms(scenario)
    is_fresh = scenario == "fresh-machine"
    is_ready = scenario == "qs-rs-ready"
    lbl_enabled = msg("tui_state_enabled")
    lbl_ok = msg("tui_wiz_state_pkg_ok")
    lbl_miss = msg("tui_wiz_state_pkg_miss")
    lbl_dl = msg("tui_wiz_state_dl")
    core = [
        ComponentMeta("fish", False, False, text("Fish Shell 配置与预设 Fisher 插件集", "Fish shell config and pinned Fisher plugins"), "~/.config/fish", ("fish",), () if not is_fresh else ("fish",), False, False, "official", "missing" if is_fresh else "enabled", lbl_miss if is_fresh else lbl_enabled, ("fish_variables",)),
        ComponentMeta("kitty", False, False, text("Kitty 终端配置（支持透明度形态）", "Kitty terminal config (opacity forms)"), "~/.config/kitty", ("kitty",), () if not is_fresh else ("kitty",), False, False, "official", "missing" if is_fresh else "installed", lbl_miss if is_fresh else lbl_ok, ("current-theme.conf",)),
        ComponentMeta("noctalia", False, False, text("Noctalia V5 桌面外壳（顶栏、通知、壁纸）", "Noctalia V5 desktop shell (bar, notifications, wallpaper)"), "~/.config/noctalia", ("noctalia",), ("noctalia",), False, False, "official", "missing", lbl_miss),
        ComponentMeta("starship", False, False, text("Starship 终端提示符主题", "Starship prompt theme"), "~/.config/starship.toml", ("starship",), (), False, False, "official", "installed", lbl_ok),
    ]
    opt = [
        ComponentMeta("fcitx5-rime", True, False, text("中文输入法 + 雾凇拼音（含 AUR）", "Chinese IME + rime-ice (AUR)"), "~/.config/fcitx5", ("fcitx5", "rime-ice-git"), ("rime-ice-git",), True, False, "official", "missing", lbl_miss),
        ComponentMeta("greeter", True, False, text("Noctalia 登录界面（需 sudo）", "Noctalia login greeter (requires sudo)"), "/etc/greetd", ("greetd", "noctalia-greeter"), ("noctalia-greeter",), True, True, "official", "missing", lbl_miss),
        ComponentMeta("zed", True, False, text("Zed 编辑器配置与主题联动", "Zed editor config with theme sync"), "~/.config/zed", ("zed",), (), False, False, "official", "installed", lbl_ok),
        ComponentMeta("wallpapers", True, True, text("默认壁纸与视频壁纸包", "Default wallpaper and video pack"), "~/Pictures/Wallpapers", (), (), False, False, "official", "missing" if is_fresh else "downloaded", lbl_miss if is_fresh else lbl_dl),
    ]
    st = WizardState(
        wm="umbriel",
        shell="nyxuri-shell",
        mode="full",
        has_pacman=True,
        selected_apps={"fish", "kitty", "starship"} if is_fresh else {"fish", "kitty", "starship", "zed"},
        wallpapers=is_fresh or not is_ready,
        backup=True,
        wms=wms,
        core_apps=core,
        opt_apps=opt,
        wm_states=wm_states,
        wm_summaries=wm_sums,
        wm_packages=wm_pkgs,
    )
    pf = WizardPreflight(
        wm="umbriel",
        shell="nyxuri-shell",
        mode="full",
        skip_packages=False,
        configs=["umbriel", "fish", "kitty", "starship", *([] if is_fresh else ["zed"])],
        wallpapers=st.wallpapers,
        backup=True,
        repo_pkgs=[] if is_ready else ["ttf-material-symbols-variable", "xdg-desktop-portal-umbriel"],
        aur_pkgs=[] if is_ready else ["qs-rs-bin"],
        flatpak_pkgs=[],
        need_aur_bootstrap=is_fresh,
        needs_sudo=not is_ready,
        qs_runtime="qs-rs" if is_ready else ("missing" if is_fresh else "quickshell"),
        shell_missing_pkgs=[] if is_ready else ["qs-rs-bin"],
    )
    return st, pf


def build_mock_shell_snap(mode: str) -> Dict[str, Any]:
    if mode == "ready":
        return {
            "active": "nyxuri-shell", "running_name": "nyxuri-shell", "running_pid": 4242,
            "runtime": {"stage": "IPC_READY"}, "qs_bin": "/opt/qs-rs/bin/qs",
            "qs_runtime": "qs-rs", "missing_shell_pkgs": [],
            "qs_rs_migration_needed": False, "issues": [], "status": "ok",
        }
    if mode == "error":
        return {
            "active": "nyxuri-shell", "running_name": "none", "running_pid": None,
            "runtime": None, "qs_bin": "", "qs_runtime": "missing",
            "missing_shell_pkgs": ["qs-rs-bin", "ttf-material-symbols-variable"],
            "qs_rs_migration_needed": False,
            "issues": [{"severity": "error", "message": "last startup failed: missing qs-rs-bin"}],
            "status": "error",
        }
    return {
        "active": "nyxuri-shell", "running_name": "nyxuri-shell", "running_pid": 4242,
        "runtime": {"stage": "IPC_READY"}, "qs_bin": "/usr/bin/qs",
        "qs_runtime": "quickshell", "missing_shell_pkgs": ["qs-rs-bin"],
        "qs_rs_migration_needed": True, "issues": [], "status": "ok",
    }


def build_mock_overview(scenario: str) -> Dict[str, Any]:
    if scenario == "qs-rs-ready":
        return {
            "theme": "dark", "compositor": "umbriel", "shell": "nyxuri-shell",
            "shell_running": True, "qs_runtime": "qs-rs",
            "missing_shell_pkgs": [], "qs_rs_migration_needed": False,
            "shell_status": "ok", "enabled_count": 11,
            "drifted_count": 0, "ghost_count": 0, "residue_count": 0,
            "issues": [],
        }
    if scenario == "fresh-machine":
        return {
            "theme": "dark", "compositor": "umbriel", "shell": "nyxuri-shell",
            "shell_running": False, "qs_runtime": "missing",
            "missing_shell_pkgs": ["qs-rs-bin"], "qs_rs_migration_needed": False,
            "shell_status": "error", "enabled_count": 0,
            "drifted_count": 0, "ghost_count": 0, "residue_count": 0,
            "issues": [],
        }
    return {
        "theme": "dark", "compositor": "umbriel", "shell": "nyxuri-shell",
        "shell_running": True, "qs_runtime": "quickshell",
        "missing_shell_pkgs": ["qs-rs-bin"], "qs_rs_migration_needed": True,
        "shell_status": "ok", "enabled_count": 9,
        "drifted_count": 2, "ghost_count": 1, "residue_count": 1,
        "issues": [("umbriel", "Drifted"), ("theme", "Drifted"), ("mango", "Ghost"), ("shell.session", "Residue")],
    }


def build_mock_diffs() -> List[Tuple[str, List[str], bool]]:
    return [
        ("umbriel", [
            "--- ~/.config/umbriel/appearance.toml",
            "+++ plugins/umbriel/appearance.toml",
            "@@ -10,5 +10,5 @@",
            "-blur_opacity = 0.72",
            "+blur_opacity = 0.82",
            " corner_radius = 18",
            " xray = true",
        ], True),
        ("kitty", [
            "--- ~/.config/kitty/kitty.conf",
            "+++ plugins/kitty/kitty.conf",
            "@@ -1,3 +1,3 @@",
            "-font_size 11",
            "+font_size 12",
            " background_opacity 0.90",
        ], False),
        ("fish", [
            "--- ~/.config/fish/config.fish",
            "+++ plugins/fish/config.fish",
            "@@ -4,2 +4,3 @@",
            " status is-interactive; and begin",
            "+    set -gx NYXURI_PREVIEW 1",
            " end",
        ], False),
    ]


def _run_fake_task(task: TaskScreen) -> bool:
    task.post_phase(msg("tui_phase_deps"))
    task.post_step_start("deps", msg("tui_step_checking_deps"))
    time.sleep(0.15)
    task.post_step_finish("deps", "ok", msg("tui_step_deps_ready"))
    task.post_phase(msg("tui_phase_shell_deps"))
    task.post_step_start("qs", "qs-rs-bin", tag="AUR")
    task.post_step_line("qs", "paru -S --needed qs-rs-bin")
    time.sleep(0.15)
    task.post_step_finish("qs", "ok", "qs-rs 0.1.25")
    task.post_phase(msg("tui_phase_plugins", 3))
    for uid in ("umbriel", "fish", "kitty"):
        key = f"p:{uid}"
        task.post_step_start(key, uid, tag="default")
        time.sleep(0.08)
        task.post_step_finish(key, "ok")
    task.post_summary(True, msg("tui_prev_dry_run_ok"), [
        (msg("tui_kv_configs"), "umbriel, fish, kitty", "ok"),
        (msg("tui_kv_next"), "umbriel", None),
    ])
    task.hold_open = True
    return True


def _build_overview_preview_screen(scenario: str) -> Screen:
    class _PreviewOverview(Screen):
        BINDINGS = [
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "back", show=False),
            Binding("t", "test_toast", show=False),
            Binding("j,down", "cursor('down')", show=False),
            Binding("k,up", "cursor('up')", show=False),
        ]

        def compose(self) -> ComposeResult:
            with Vertical(id="stage"):
                yield OverviewPane(
                    None,
                    on_navigate=lambda *_a, **_kw: self._toast("ok", msg("tui_prev_dry_run")),
                    on_status=self._toast,
                    on_busy=lambda lbl: self.query_one("#toast-footer", ToastFooter).begin_inline(lbl),
                    on_lang=self._toggle_lang,
                    id="prev-overview",
                )
                yield ToastFooter(msg("tui_prev_overview_hint"), id="toast-footer")

        def on_mount(self) -> None:
            pane = self.query_one("#prev-overview", OverviewPane)
            data = build_mock_overview(scenario)
            pane.apply_probe_data(data)
            pane.focus_primary()

        def _toast(self, kind: str, text: str) -> None:
            self.query_one("#toast-footer", ToastFooter).show_toast(kind, text)

        def _toggle_lang(self) -> None:
            nxt = "en" if get_lang() == "zh" else "zh"
            set_lang(nxt)
            self.query_one("#prev-overview", OverviewPane).refresh_labels()
            self._toast("ok", "中文" if nxt == "zh" else "English")

        def action_test_toast(self) -> None:
            self._toast("ok", msg("tui_theme_val_dark"))

        def action_cursor(self, direction: str) -> None:
            self.query_one("#prev-overview", OverviewPane).cursor(direction)

        def action_back(self) -> None:
            self.dismiss(None)

        def action_cancel(self) -> None:
            self.dismiss(CANCEL)

    return _PreviewOverview()


def make_scene_screen(
    scene: str,
    scenario: str = "quickshell-fallback",
    *,
    on_notify: Optional[Callable[[str], None]] = None,
) -> Optional[Screen]:
    """Instantiate a single zero-side-effect preview screen by short name."""
    name, _, arg = scene.strip().lower().partition(":")
    st, pf = build_mock_wizard(scenario)
    if name in ("oobe", "welcome"):
        def _pick(action: str) -> None:
            if action == "skip":
                if on_notify:
                    on_notify(msg("tui_prev_dry_run"))
                return
            scr = SetupWizardScreen(initial_step=2 if action == "express" else 0, state=st, preflight_fn=lambda _s: pf)
            if hasattr(screen, "app") and screen.app is not None:
                screen.app.push_screen(scr, lambda _res: (screen.dismiss(None) if on_notify is None else None))

        screen: Screen = WelcomeScreen(_pick)
        return screen
    if name == "wizard":
        idx = int(arg) - 1 if arg in ("1", "2", "3") else 0
        return SetupWizardScreen(initial_step=idx, state=st, preflight_fn=lambda _s: pf)
    if name == "shell":
        mode = arg if arg in ("fallback", "ready", "error") else ("ready" if scenario == "qs-rs-ready" else "fallback")
        return ShellModal(initial_snapshot=build_mock_shell_snap(mode))
    if name == "sync":
        return ConfigSyncScreen(build_mock_diffs(), focus_uid="umbriel")
    if name == "overview":
        return _build_overview_preview_screen(scenario)
    if name == "task":
        return TaskScreen(msg("tui_prev_scene_task"), _run_fake_task, hold_on_output=True)
    if name in ("confirm", "modals"):
        if arg == "danger" or name == "modals":
            return ConfirmScreen([msg("tui_remove_confirm", "demo-plugin")], [msg("tui_choice_cancel"), msg("tui_choice_delete")], default=0, context=[msg("tui_uninstall_no_pkgs")])
        return ConfirmScreen([msg("tui_sync_confirm", msg("tui_sync_mode_safe"), 2)], [msg("tui_sync_btn_go"), msg("tui_choice_cancel")], default=0)
    if name == "checklist":
        return ChecklistScreen(msg("tui_prev_scene_modals"), [
            CheckboxEntry("sep1", msg("tui_wiz_sec_wm"), is_separator=True),
            CheckboxEntry("umbriel", f"umbriel  {plain(msg('running'))}", checked=True, radio_group="wm", note=text("主力合成器", "Primary compositor")),
            CheckboxEntry("niri", f"niri  {plain(msg('installed'))}", checked=False, radio_group="wm", note=text("官方支持", "Officially supported")),
            CheckboxEntry("sep2", msg("tui_wiz_sec_opts"), is_separator=True),
            CheckboxEntry("backup", msg("tui_wiz_opt_backup"), checked=True, count_in_summary=False, note=msg("master_note_backup")),
        ])
    if name == "password":
        return PasswordPromptScreen(lambda pw: pw == "nyxuri")
    if name == "loading":
        return LoadingScreen(msg("tui_wiz_checking"), lambda: time.sleep(1.5))
    return None


class PreviewHubScreen(Screen):
    """Minimal vertical-spine launcher for previewing all TUI screens safely."""

    def __init__(self, scenario: str = "quickshell-fallback") -> None:
        super().__init__()
        self._scenario = scenario if scenario in SCENARIOS else SCENARIOS[0]
        self._bindings = BindingsMap([
            Binding("ctrl+c", "cancel", show=False, priority=True),
            Binding("escape,q", "quit_preview", show=False),
            Binding("j,down", "cursor('down')", show=False),
            Binding("k,up", "cursor('up')", show=False),
            Binding("s,S", "cycle_scenario", show=False),
            Binding("l,L", "toggle_lang", show=False),
        ])

    def _rows(self) -> List[Content]:
        total_w = 46
        rows: List[Content] = []
        for scene_id, label_key in SCENES:
            lbl = msg(label_key)
            tag_w = display_width(scene_id)
            name = truncate_display(lbl, max(8, total_w - tag_w - 2))
            gap = max(2, total_w - display_width(name) - tag_w)
            rows.append(Content.assemble(name, " " * gap, (scene_id, "$nyx-dim")))
        return rows

    def compose(self) -> ComposeResult:
        with Vertical(id="welcome-stage"):
            yield Static("", classes="optical-top")
            yield Wordmark()
            yield Static(msg("tui_prev_header", self._scenario), id="welcome-env", markup=False)
            with Vertical(id="overview-list-center"):
                with Vertical(id="overview-list-wrap"):
                    yield SpineList(self._rows(), dim_on_blur=False, id="prev-list")
            yield Static("", classes="optical-bottom")
            yield ToastFooter(msg("tui_prev_hint"), id="toast-footer")

    def on_mount(self) -> None:
        lst = self.query_one("#prev-list", SpineList)
        lst.highlighted = 0
        lst.focus()

    def _refresh(self) -> None:
        self.query_one("#welcome-env", Static).update(msg("tui_prev_header", self._scenario))
        lst = self.query_one("#prev-list", SpineList)
        cur = lst.highlighted or 0
        lst.set_items(self._rows(), (), cur)
        self.query_one("#toast-footer", ToastFooter).set_hint(msg("tui_prev_hint"))

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option_list.id != "prev-list":
            return
        idx = event.option_index
        if not (0 <= idx < len(SCENES)):
            return
        scene_id = SCENES[idx][0]
        if scene_id == "modals":
            self.app.push_screen(make_scene_screen("confirm:danger", self._scenario), lambda _r: None)
            return
        scr = make_scene_screen(
            scene_id,
            self._scenario,
            on_notify=lambda t: self.query_one("#toast-footer", ToastFooter).show_toast("ok", t),
        )
        if scr is not None:
            self.app.push_screen(scr, self._on_scene_closed)

    def _on_scene_closed(self, result: Any) -> None:
        if result == CANCEL:
            self.app.exit(CANCEL)
            return
        if isinstance(result, dict):
            self.query_one("#toast-footer", ToastFooter).show_toast("ok", msg("tui_prev_dry_run"))
        self.query_one("#prev-list", SpineList).focus()

    def action_cycle_scenario(self) -> None:
        nxt = (SCENARIOS.index(self._scenario) + 1) % len(SCENARIOS)
        self._scenario = SCENARIOS[nxt]
        self._refresh()
        self.query_one("#toast-footer", ToastFooter).show_toast("ok", self._scenario)

    def action_toggle_lang(self) -> None:
        nxt = "en" if get_lang() == "zh" else "zh"
        set_lang(nxt)
        self._refresh()
        self.query_one("#toast-footer", ToastFooter).show_toast("ok", "中文" if nxt == "zh" else "English")

    def action_cursor(self, direction: str) -> None:
        getattr(self.query_one("#prev-list", SpineList), f"action_cursor_{direction}")()

    def action_quit_preview(self) -> None:
        self.app.exit(0)

    def action_cancel(self) -> None:
        self.app.exit(CANCEL)


def list_scenes() -> List[str]:
    return [scene_id for scene_id, _ in SCENES] + ["confirm", "confirm:danger", "checklist", "password", "loading"]


def run_preview(scene: str = "", scenario: str = "quickshell-fallback") -> int:
    """Launch the zero-side-effect preview hub or a specific scene."""
    from nyxuri.state import store

    store.apply_saved_lang()
    if scene:
        scr = make_scene_screen(scene, scenario)
        if scr is None:
            return 2
        app = NyxuriApp(initial_screen_factory=lambda: scr)
    else:
        app = NyxuriApp(initial_screen_factory=lambda: PreviewHubScreen(scenario))
    result = app.run_persistent()
    return 130 if result == CANCEL else 0
