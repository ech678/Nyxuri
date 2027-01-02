"""System health diagnostics (System Doctor) and diagnostic report exporter."""

import concurrent.futures
import datetime
import json
import os
import platform
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import List, Optional

from nyxuri.system.env import (
    ANSI_ESCAPE_RE,
    FCITX_THEME,
    GREETER_ETC_CFG,
    GREETER_PKG,
    GREETER_SESSION_BIN,
    PROJECT_NAME,
    THEME_ENGINE,
    check_path_occlusion,
    get_env_var,
)
from nyxuri.system import ask
from nyxuri.system.compositors import COMPOSITORS, get_compositor, get_main_wm, portal_conf_name, session_wm
from nyxuri.system.env import get_env, get_pics_dir, log_msg, timed_run
from nyxuri.system.fs import atomic_write_text
from nyxuri.system.i18n import msg, text
from nyxuri.system.proc import run_cmd as _proc_run_cmd
from nyxuri.state import store
from nyxuri.deploy.deploy import discover_config_items
from nyxuri.deploy.forms import _find_form_src, read_active_form
from nyxuri.deploy.manifest import load_manifest


def classify_gpu_devices(lspci_text: str) -> str:
    """Describe listed GPU vendors, without inferring the active renderer."""
    vendors = set()
    for raw in lspci_text.splitlines():
        line = raw.lower()
        if any(kind in line for kind in (
            "vga compatible controller:", "display controller:", "3d controller:",
        )):
            vendors.add("nvidia" if "nvidia" in line else "other")
    if vendors == {"nvidia", "other"}:
        return "NVIDIA + other GPU devices"
    if vendors == {"nvidia"}:
        return "NVIDIA GPU devices only"
    if vendors == {"other"}:
        return "Other GPU devices only"
    return "Unknown"


def _enable_hint(plugin: str) -> str:
    if ask.owns_tty():
        return f"nyxuri on {plugin}"
    return text(f"在插件工坊启用 {plugin}", f"enable {plugin} in Plugin workshop")


def _check_compositor(env: object) -> None:
    xdg_curr = os.environ.get("XDG_CURRENT_DESKTOP", "")
    matched_comp = None
    for comp in COMPOSITORS.values():
        if comp.id == xdg_curr.lower() or comp.id in xdg_curr.lower():
            matched_comp = comp
            break

    if matched_comp:
        print(msg("doctor_ok", text(f"合成器: {xdg_curr} 正在运行", f"Compositor: {xdg_curr} is running")))
    else:
        current = xdg_curr or text("未知", "Unknown")
        print(msg("doctor_warn", text(
            f"合成器: 当前桌面为 {current}，未检测到支持的合成器正在运行",
            f"Compositor: current desktop is {current}; no supported compositor is running",
        )))

def _check_wayland_session(env: object) -> None:
    xdg_curr = os.environ.get("XDG_CURRENT_DESKTOP", "").lower()
    target_wm = session_wm(xdg_curr)
    sess_file = Path(f"/usr/share/wayland-sessions/{target_wm}.desktop")
    if sess_file.is_file():
        print(msg("doctor_ok", text(f"会话: {target_wm} Wayland 入口已注册", f"Session: {target_wm} Wayland entry is registered")))
    else:
        print(msg("doctor_warn", text(f"会话: 缺少 {sess_file}", f"Session: {sess_file} is missing")))

def _report_running_shell_runtime(running_pid: int) -> None:
    from nyxuri.host.shell import (
        probe_nyxuri_shell_diagnostics,
        probe_nyxuri_shell_runtime,
        shell_ipc_dir,
        shell_log_path,
    )

    runtime = probe_nyxuri_shell_runtime(running_pid)
    if runtime is None:
        try:
            resolved = shell_ipc_dir(running_pid) is not None
        except (OSError, ValueError, RuntimeError):
            resolved = False
        if resolved:
            print(msg("doctor_err", text(
                f"桌面外壳: Nyxuri Shell 进程在运行但 IPC 状态未响应（可运行 nyxuri shell restart；日志: {shell_log_path('nyxuri-shell')}）",
                f"Desktop Shell: Nyxuri Shell process is running but IPC status did not respond (run: nyxuri shell restart; log: {shell_log_path('nyxuri-shell')})",
            )))
        else:
            print(msg("doctor_warn", text(
                "桌面外壳: Nyxuri Shell 进程在运行但 IPC 状态未响应",
                "Desktop Shell: Nyxuri Shell process is running but IPC status did not respond",
            )))
        return
    stage = str(runtime.get("stage") or "unknown")
    failure_reason = str(runtime.get("failure_reason") or "").strip()
    units = runtime.get("units") or {}
    if stage == "FAILED" or failure_reason:
        print(msg("doctor_err", text(
            f"桌面外壳: Nyxuri Shell 启动失败 ({failure_reason or stage})；可运行 nyxuri shell restart；日志: {shell_log_path('nyxuri-shell')}",
            f"Desktop Shell: Nyxuri Shell startup failed ({failure_reason or stage}); run: nyxuri shell restart; log: {shell_log_path('nyxuri-shell')}",
        )))
    elif "loaded" in units and "declared" in units:
        print(msg("doctor_ok", text(
            f"桌面外壳运行态: {stage} · 已装载单元 {units['loaded']}/{units['declared']}",
            f"Desktop Shell runtime: {stage} · {units['loaded']}/{units['declared']} units loaded",
        )))
    tripped = runtime.get("tripped_units") or []
    if tripped:
        summary = ", ".join(f"{u.get('unit', '?')} ({u.get('reason', '?')})" for u in tripped)
        print(msg("doctor_warn", text(f"桌面外壳熔断单元: {summary}", f"Desktop Shell tripped units: {summary}")))
    diagnostics = probe_nyxuri_shell_diagnostics(running_pid)
    if not isinstance(diagnostics, dict) or diagnostics.get("status") == "unavailable":
        return
    unhealthy = [e for e in (diagnostics.get("services") or []) if isinstance(e, dict) and e.get("state") in ("restarting", "tripped")]
    if unhealthy:
        summary = ", ".join(f"{e.get('id', '?')} ({e.get('state')}, restarts {e.get('restarts')}/{e.get('maxRestarts')})" for e in unhealthy)
        level = "doctor_err" if any(e.get("state") == "tripped" for e in unhealthy) else "doctor_warn"
        print(msg(level, text(f"桌面外壳服务健康: {summary}", f"Desktop Shell service health: {summary}")))
    rejected = [e for e in (diagnostics.get("errors") or []) if isinstance(e, dict) and str(e.get("source") or "").startswith("plugin:")]
    if rejected:
        summary = "; ".join(f"{str(e.get('source') or '').split(':', 1)[-1]}: {e.get('message', '')}" for e in rejected)
        print(msg("doctor_warn", text(f"桌面外壳插件被拒绝: {summary}", f"Desktop Shell rejected plugins: {summary}")))


def _check_shell_provider(env: object) -> None:
    from nyxuri.host.shell import probe_running_shell, read_startup_record, resolve_custom_bin, shell_log_path, startup_record_issue

    current = store.active_shell()
    custom_bin = resolve_custom_bin() or store.custom_shell_bin() or get_env_var("CUSTOM_SHELL_BIN", "")
    binary_ready = bool(custom_bin and os.path.isfile(custom_bin) and os.access(custom_bin, os.X_OK))
    if current == "noctalia":
        ok = bool(shutil.which(THEME_ENGINE))
        print(msg("doctor_ok" if ok else "doctor_warn", text("桌面外壳: 当前选用 Noctalia" if ok else "桌面外壳: 当前选用 Noctalia 但未在 PATH 中找到", "Desktop Shell: Noctalia active" if ok else "Desktop Shell: Noctalia selected but missing from PATH")))
    elif binary_ready:
        print(msg("doctor_ok", text(f"桌面外壳: Nyxuri Shell ({custom_bin}) 可用", f"Desktop Shell: Nyxuri Shell ({custom_bin}) available")))
    else:
        print(msg("doctor_warn", text(f"桌面外壳: Nyxuri Shell ({custom_bin or '未配置'}) 不可执行，将回退 Noctalia", f"Desktop Shell: Nyxuri Shell ({custom_bin or 'not configured'}) not executable; will fallback to Noctalia")))
    running_name = ""
    running_pid: Optional[int] = None
    if os.environ.get("WAYLAND_DISPLAY"):
        running_name, running_pid = probe_running_shell()
        if running_name == "nyxuri-shell" and running_pid:
            _report_running_shell_runtime(running_pid)
        if current == "nyxuri-shell" and running_name != "nyxuri-shell":
            print(msg("doctor_err", text(f"桌面外壳: 当前设置为 Nyxuri Shell，但运行的是 {running_name or 'none'}（下一步: nyxuri shell status / nyxuri shell switch nyxuri-shell；日志: {shell_log_path('nyxuri-shell')}）", f"Desktop Shell: Nyxuri Shell is selected but the running shell is {running_name or 'none'} (next: nyxuri shell status / nyxuri shell switch nyxuri-shell; log: {shell_log_path('nyxuri-shell')})")))
        elif current == "noctalia" and running_name == "nyxuri-shell":
            print(msg("doctor_err", text("桌面外壳: 当前设置为 Noctalia，但 Nyxuri Shell 正在运行（下一步: nyxuri shell switch noctalia）", "Desktop Shell: Noctalia is selected but Nyxuri Shell is running (next: nyxuri shell switch noctalia)")))
        elif current == "noctalia" and running_name == "none":
            print(msg("doctor_warn", text("桌面外壳: 当前选用 Noctalia，但未检测到运行中的外壳", "Desktop Shell: Noctalia is selected but no running shell was detected")))
        elif current == "noctalia" and running_name == "noctalia" and running_pid:
            print(msg("doctor_ok", text(f"桌面外壳运行态: noctalia (PID {running_pid})", f"Desktop Shell runtime: noctalia (PID {running_pid})")))
    issue = startup_record_issue(read_startup_record(), active=current, running_name=running_name)
    if issue:
        message = str(issue.get("message") or "")
        if issue.get("log_path"):
            message += f" (log: {issue['log_path']})"
        if issue.get("hint"):
            message += f"; next: {issue['hint']}"
        print(msg("doctor_err" if issue.get("severity") == "error" else "doctor_warn", text(f"桌面外壳上次启动: {message}", f"Desktop Shell last startup: {message}")))

def _check_noctalia(env: object) -> None:
    if store.active_shell() != "noctalia":
        return
    if not shutil.which(THEME_ENGINE):
        print(msg("doctor_err", text(f"{THEME_ENGINE}: 未在 PATH 中找到", f"{THEME_ENGINE}: not found in PATH")))
    else:
        try:
            res = timed_run([THEME_ENGINE, "msg", "status"], 10, capture_output=True, check=False)
            if res is not None and res.returncode == 0:
                print(msg("doctor_ok", text(f"{THEME_ENGINE}: 守护进程响应正常", f"{THEME_ENGINE}: daemon is responding")))
            else:
                print(msg("doctor_err", text(f"{THEME_ENGINE}: 守护进程未运行", f"{THEME_ENGINE}: daemon is not running")))
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError):
            print(msg("doctor_err", text(f"{THEME_ENGINE}: 守护进程未运行", f"{THEME_ENGINE}: daemon is not running")))

def _check_wallpapers(env: object) -> None:
    wp_dir = get_pics_dir() / "Wallpapers"
    if wp_dir.is_dir():
        print(msg("doctor_ok", text(f"壁纸目录: {wp_dir}", f"Wallpapers: {wp_dir}")))
    else:
        print(msg("doctor_err", text(f"壁纸目录不存在: {wp_dir}", f"Wallpapers directory is missing: {wp_dir}")))

def _check_core_deps(env: object) -> None:
    base_tools = (THEME_ENGINE, "fish", "starship")
    missing = 0
    for cmd in base_tools:
        if not shutil.which(cmd):
            print(msg("doctor_err", text(f"依赖: PATH 中缺少 {cmd}", f"Dependency: {cmd} is missing from PATH")))
            missing += 1
    if missing == 0:
        tools = ", ".join(base_tools)
        print(msg("doctor_ok", text(f"核心依赖已安装: {tools}", f"Core dependencies installed: {tools}")))

    plugins_state = store.all_plugins()
    xdg_curr = os.environ.get("XDG_CURRENT_DESKTOP", "").lower()

    for comp_id, comp in COMPOSITORS.items():
        is_deployed = plugins_state.get(comp_id, {}).get("state") == "enabled"
        is_current_desktop = comp_id == xdg_curr or comp_id in xdg_curr
        if is_deployed or is_current_desktop:
            bin_name = comp.reload_argv[0] if comp.reload_argv else comp_id
            if shutil.which(bin_name):
                print(msg("doctor_ok", text(f"合成器依赖已安装: {comp.display_name} ({bin_name})", f"Compositor dependency installed: {comp.display_name} ({bin_name})")))
            else:
                print(msg("doctor_err", text(f"依赖: PATH 中缺少合成器 {comp.display_name} ({bin_name})", f"Dependency: compositor {comp.display_name} ({bin_name}) is missing from PATH")))

def _check_matugen(env: object) -> None:
    """Palette extraction engine — optional by contract, loud when absent."""
    if shutil.which("matugen"):
        res = timed_run(["matugen", "--version"], 5, capture_output=True, text=True, check=False)
        if res is None or res.returncode != 0:
            print(msg("doctor_warn", text(
                "取色引擎: matugen 存在但 --version 探测失败",
                "Color engine: matugen is present but its --version probe failed")))
            return
        version = res.stdout.strip()
        print(msg("doctor_ok", text(f"取色引擎: matugen {version}", f"Color engine: matugen {version}")))
        return
    print(msg("doctor_warn", text(
        "取色引擎: 缺少 matugen — Shell 使用内置回退色，壁纸取色不可用（可选依赖）",
        "Color engine: matugen is missing — the shell falls back to builtin colors; wallpaper extraction is unavailable (optional dependency)")))


def _check_nyxuri_shell_deps(env: object) -> None:
    """Check core runtime packages required when nyxuri-shell is the active shell."""
    from nyxuri.host.shell import NYXURI_SHELL_REQUIRED_PACKAGES, missing_nyxuri_shell_packages
    from nyxuri.host.shell_paths import is_qs_rs_bin, resolve_qs_bin

    if store.active_shell() != "nyxuri-shell":
        return
    qs_bin = resolve_qs_bin()
    runtime_label = ("qs-rs" if is_qs_rs_bin(qs_bin) else "quickshell") if qs_bin else "missing"
    missing = missing_nyxuri_shell_packages()
    if missing:
        joined = " ".join(missing)
        print(msg("doctor_err", text(
            f"Nyxuri Shell 缺少运行依赖: {joined}（运行时: {runtime_label}；请运行 sudo pacman -S {joined}）",
            f"Nyxuri Shell missing runtime dependencies: {joined} (runtime: {runtime_label}; run: sudo pacman -S {joined})",
        )))
        return
    print(msg("doctor_ok", text(
        f"Nyxuri Shell 核心运行依赖已就绪（运行时: {runtime_label}）: {', '.join(NYXURI_SHELL_REQUIRED_PACKAGES)}",
        f"Nyxuri Shell core runtime dependencies installed (runtime: {runtime_label}): {', '.join(NYXURI_SHELL_REQUIRED_PACKAGES)}",
    )))


def _check_scripts(env: object) -> None:
    config_dir = env.config_dir
    active_comp = get_compositor()
    scripts_info = [
        (f"{THEME_ENGINE}/wallpaper-hook.sh", "wallpaper-hook.sh"),
        (f"{THEME_ENGINE}/mpvpaper-sync.sh", "mpvpaper-sync.sh"),
        (f"{THEME_ENGINE}/tools/orbit-launcher.py", "orbit-launcher.py"),
        (f"{THEME_ENGINE}/tools/wallpaper-picker.py", "wallpaper-picker.py"),
        ("nyxuri/scripts/session-shell.sh", "session-shell.sh"),
        ("nyxuri/scripts/shell-action.sh", "shell-action.sh"),
    ]
    if active_comp.scripts_subpath:
        for script_name in active_comp.essential_scripts:
            scripts_info.append((f"{active_comp.scripts_subpath}/{script_name}", script_name))

    for rel_path, name in scripts_info:
        full_path = config_dir / rel_path
        if full_path.is_file() and not full_path.is_symlink():
            if os.access(full_path, os.X_OK):
                print(msg("doctor_ok", text(f"脚本可执行: {name}", f"Script is executable: {name}")))
            else:
                print(msg("doctor_warn", text(f"脚本缺少执行权限，正在修复: {name}", f"Script was not executable; fixing: {name}")))
                try:
                    full_path.chmod(0o755)
                except OSError as exc:
                    print(msg("doctor_warn", text(f"无法修复执行权限: {name} ({exc})",
                                                 f"Could not fix execute permission: {name} ({exc})")))
        else:
            print(msg("doctor_warn", text(f"脚本缺失，未部署: {name}", f"Script is missing (not deployed): {name}")))

    plugins_data = env.data_dir / "plugins"
    if plugins_data.is_dir():
        for p in plugins_data.iterdir():
            if not p.is_dir() or p.name.startswith("."):
                continue
            for item in p.iterdir():
                if item.is_file() and not item.is_symlink() and (item.suffix in (".py", ".sh") or os.access(item, os.X_OK)):
                    if os.access(item, os.X_OK):
                        print(msg("doctor_ok", text(f"插件脚本可执行: {p.name}/{item.name}", f"Plugin script is executable: {p.name}/{item.name}")))
                    else:
                        print(msg("doctor_warn", text(f"插件脚本缺少执行权限，正在修复: {p.name}/{item.name}", f"Plugin script was not executable; fixing: {p.name}/{item.name}")))
                        try:
                            item.chmod(0o755)
                        except OSError as exc:
                            print(msg("doctor_warn", text(f"无法修复执行权限: {item.name} ({exc})",
                                                         f"Could not fix execute permission: {item.name} ({exc})")))

def _check_eyecare(env: object) -> None:
    if shutil.which("wlsunset"):
        print(msg("doctor_ok", text("护眼模式: wlsunset 已安装", "Eye Care: wlsunset is installed")))
    else:
        print(msg("doctor_warn", text("护眼模式: 缺少 wlsunset", "Eye Care: wlsunset is missing")))

def _check_scratchpad(env: object) -> None:
    if shutil.which("tmux"):
        print(msg("doctor_ok", text("Scratchpad: tmux 已安装", "Scratchpad: tmux is installed")))
    else:
        print(msg("doctor_warn", text("Scratchpad: 缺少 tmux", "Scratchpad: tmux is missing")))

def _check_orbit(env: object) -> None:
    # Check if Orbit tools are present (either first-party in noctalia or installed plugins)
    launcher = env.config_dir / THEME_ENGINE / "tools" / "orbit-launcher.py"
    src_launcher = env.plugins_src / THEME_ENGINE / "tools" / "orbit-launcher.py"
    has_launcher = launcher.is_file() or src_launcher.is_file()

    has_orbit_plugin = False
    plugins_data = env.data_dir / "plugins"
    if plugins_data.is_dir():
        for p in plugins_data.iterdir():
            if not p.is_dir():
                continue
            if (p / "manifest.toml").is_file():
                try:
                    m = load_manifest(p)
                    if "gtk-layer-shell" in (m.packages_repo + m.packages_aur):
                        has_orbit_plugin = True
                        break
                except (OSError, ValueError, KeyError, TypeError):
                    pass

    if not has_launcher and not has_orbit_plugin:
        return
    try:
        res = timed_run(
            [sys.executable, "-c", "import gi; gi.require_version('Gtk', '3.0'); gi.require_version('GtkLayerShell', '0.1')"],
            10, capture_output=True, check=False,
        )
        if res is not None and res.returncode == 0:
            print(msg("doctor_ok", text("Orbit: GtkLayerShell Python 运行环境可用", "Orbit: GtkLayerShell Python runtime is available")))
        else:
            print(msg("doctor_warn", text(
                "Orbit: 缺少 GtkLayerShell Python 绑定，请安装 python-gobject 与 gtk-layer-shell",
                "Orbit: GtkLayerShell Python bindings are missing; install python-gobject and gtk-layer-shell",
            )))
    except (ImportError, ValueError, OSError):
        print(msg("doctor_warn", text("Orbit: 缺少 GtkLayerShell Python 绑定", "Orbit: GtkLayerShell Python bindings are missing")))

def _check_shell(env: object) -> None:
    curr_shell = os.environ.get("SHELL", "")
    if "fish" in curr_shell:
        print(msg("doctor_ok", text(f"默认 Shell: fish ({curr_shell})", f"Default shell: fish ({curr_shell})")))
    else:
        current = curr_shell or text("未知", "Unknown")
        print(msg("doctor_warn", text(
            f"默认 Shell: {current}；可运行 chsh -s /usr/bin/fish 切换",
            f"Default shell: {current}; use chsh -s /usr/bin/fish to switch",
        )))

def _check_fisher(env: object) -> None:
    if (env.config_dir / "fish" / "fish_plugins").is_file():
        print(msg("doctor_ok", text("Fisher: fish_plugins 已部署", "Fisher: fish_plugins is deployed")))
    else:
        print(msg("doctor_warn", text("Fisher: 缺少 ~/.config/fish/fish_plugins", "Fisher: ~/.config/fish/fish_plugins is missing")))

def _check_audio(env: object) -> None:
    if shutil.which("wpctl"):
        print(msg("doctor_ok", text("音频控制: wpctl (WirePlumber) 可用", "Audio Control: wpctl (WirePlumber) is available")))
    else:
        print(msg("doctor_warn", text("音频控制: 缺少 wpctl", "Audio Control: wpctl is missing")))

def _check_brightness(env: object) -> None:
    if shutil.which("ddcutil") or shutil.which("brightnessctl"):
        print(msg("doctor_ok", text("亮度控制: ddcutil / brightnessctl 可用", "Brightness Control: ddcutil / brightnessctl is available")))
    else:
        print(msg("doctor_warn", text("亮度控制: 缺少 ddcutil 和 brightnessctl", "Brightness Control: ddcutil and brightnessctl are missing")))

def _check_portal_active(env: object) -> None:
    portal_active = False
    if shutil.which("systemctl"):
        try:
            res = _proc_run_cmd(["systemctl", "--user", "is-active", "xdg-desktop-portal"], capture_output=True, check=False, timeout=10)
            portal_active = res.returncode == 0
        except (OSError, subprocess.SubprocessError):
            pass
    if not portal_active:
        try:
            res = _proc_run_cmd(["pgrep", "-f", "xdg-desktop-portal"], capture_output=True, check=False, timeout=10)
            portal_active = res.returncode == 0
        except (OSError, subprocess.SubprocessError):
            pass
    if portal_active:
        print(msg("doctor_ok", text("桌面门户: xdg-desktop-portal 正在运行", "Desktop Portal: xdg-desktop-portal is active")))
    else:
        print(msg("doctor_warn", text("桌面门户: xdg-desktop-portal 未运行", "Desktop Portal: xdg-desktop-portal is not active")))

def _check_portal_gtk(env: object) -> None:
    if shutil.which("pacman"):
        try:
            res = _proc_run_cmd(["pacman", "-Qq", "xdg-desktop-portal-gtk"], capture_output=True, check=False, timeout=10)
            if res.returncode == 0:
                print(msg("doctor_ok", text("桌面门户: xdg-desktop-portal-gtk 后端已安装", "Desktop Portal: xdg-desktop-portal-gtk backend is installed")))
            else:
                print(msg("doctor_warn", text("桌面门户: 缺少 xdg-desktop-portal-gtk", "Desktop Portal: xdg-desktop-portal-gtk is missing")))
        except (OSError, subprocess.SubprocessError):
            pass

def _check_portal_config(env: object) -> None:
    xdg_curr = os.environ.get("XDG_CURRENT_DESKTOP", "").lower()
    target = portal_conf_name(xdg_curr)
    portal_conf = env.config_dir / "xdg-desktop-portal" / target
    portal_conf2 = env.config_dir / "xdg-desktop-portal" / "portals.conf"
    if portal_conf.is_file():
        print(msg("doctor_ok", text(f"桌面门户: {target} 路由已配置", f"Desktop Portal: {target} routing is configured")))
    elif portal_conf2.is_file():
        print(msg("doctor_ok", text("桌面门户: portals.conf 路由已配置", "Desktop Portal: portals.conf routing is configured")))
    else:
        print(msg("doctor_warn", text(f"桌面门户: 缺少 {target} 路由配置",
                                     f"Desktop Portal: {target} routing is not configured")))

_MIN_HOME_FREE_KIB = 10 * 1024 * 1024  # 10 GiB expressed in KiB
_GIB_KIB = 1024 * 1024
_MIB_KIB = 1024

def _check_disk_space(env: object) -> None:
    try:
        res = _proc_run_cmd(["df", "-k", "--output=avail", str(env.home)], capture_output=True, text=True, check=False, timeout=10)
        lines = res.stdout.strip().splitlines()
        if len(lines) >= 2:
            free_kb = int(lines[1].strip())
            if free_kb < _MIN_HOME_FREE_KIB:
                if free_kb >= _GIB_KIB:
                    free_human = f"{free_kb / _GIB_KIB:.1f} GiB"
                elif free_kb >= _MIB_KIB:
                    free_human = f"{free_kb / _MIB_KIB:.1f} MiB"
                else:
                    free_human = f"{free_kb} KiB"
                print(msg("doctor_warn", text(f"磁盘空间: $HOME 仅剩 {free_human}", f"Disk Space: only {free_human} free on $HOME")))
            else:
                print(msg("doctor_ok", text("磁盘空间: $HOME 空间充足", "Disk Space: sufficient free space on $HOME")))
    except (OSError, ValueError, subprocess.SubprocessError):
        pass

def _plugin_state(uid: str) -> str:
    """State of one plugin ('enabled' / 'disabled' / '' when never switched)."""
    rec = store.get_plugin(uid)
    return (rec or {}).get("state", "")


def _check_fcitx_skin(env: object) -> None:
    if shutil.which("fcitx5") or (env.config_dir / "fcitx5" / "conf" / "classicui.conf").is_file():
        if _plugin_state("fcitx5-rime") == "enabled":
            print(msg("doctor_ok", text("Fcitx5: NyxMellow 皮肤已启用", "Fcitx5: NyxMellow skin is enabled")))
        else:
            print(msg("doctor_warn", text(
                f"Fcitx5: {FCITX_THEME} 皮肤未启用（{_enable_hint('fcitx5-rime')}）",
                f"Fcitx5: {FCITX_THEME} skin not enabled ({_enable_hint('fcitx5-rime')})",
            )))

def _check_gtk_theme(env: object) -> None:
    rendered = False
    registered = False
    for gtk_dir in ("gtk-3.0", "gtk-4.0"):
        css = env.config_dir / gtk_dir / "gtk.css"
        if css.is_file():
            try:
                if "@define-color accent_bg_color" in css.read_text(encoding="utf-8", errors="ignore"):
                    rendered = True
                    continue
            except OSError:
                pass
    noctalia_conf = env.config_dir / "noctalia" / "noctalia-config.toml"
    if noctalia_conf.is_file():
        try:
            content = noctalia_conf.read_text(encoding="utf-8", errors="ignore")
            registered = "theme.templates.user.nyxuri_gtk3" in content or "theme.templates.user.nyxmellow" in content
        except OSError:
            pass
    if rendered:
        print(msg("doctor_ok", text("GTK 主题: 已渲染并跟随壁纸", "GTK theme: rendered, following wallpaper")))
    elif registered:
        print(msg("doctor_warn", text(
            f"GTK 主题: 模板已注册但未渲染，请{_enable_hint('noctalia')}",
            f"GTK theme: registered but not rendered; {_enable_hint('noctalia')}",
        )))
    else:
        print(msg("doctor_warn", text("GTK 主题: 未注册", "GTK theme: not registered")))

    adw_installed = Path("/usr/share/themes/adw-gtk3").is_dir() or Path("/usr/share/themes/adw-gtk3-dark").is_dir()
    gtk3_ini = env.config_dir / "gtk-3.0" / "settings.ini"
    targets_adw = False
    if gtk3_ini.is_file():
        try:
            targets_adw = "adw-gtk3" in gtk3_ini.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            pass
    if (targets_adw or rendered or registered) and not adw_installed:
        print(msg("doctor_warn", text(
            f"GTK 主题: 缺少 adw-gtk-theme（GTK3 应用将回退原生 Adwaita，请{_enable_hint('theme')} 补齐）",
            f"GTK theme: adw-gtk-theme is missing (GTK3 apps fallback to default Adwaita; {_enable_hint('theme')})",
        )))

def _check_vm(env: object) -> None:
    if shutil.which("lspci"):
        try:
            res = _proc_run_cmd(["lspci"], capture_output=True, text=True, check=False, env={**os.environ, "LC_ALL": "C"}, timeout=10)
            if re.search(r"VMware|VirtualBox|QEMU|Virtio", res.stdout, re.IGNORECASE):
                print(msg("doctor_warn", text("检测到虚拟机。请确保 VM 设置中已启用 3D 图形加速", "Virtual Machine detected. Ensure 3D Graphics Acceleration is enabled in VM settings")))
        except (OSError, subprocess.SubprocessError):
            pass

def _check_greeter(env: object) -> None:
    """Greeter state: session binary + /etc/greetd usage + service enabled."""
    if shutil.which(GREETER_SESSION_BIN):
        print(msg("doctor_ok", text(f"{GREETER_PKG}: 已安装", f"{GREETER_PKG}: installed")))
    else:
        print(msg("doctor_warn", text(f"{GREETER_PKG}: 未安装", f"{GREETER_PKG}: not installed")))
    cfg_uses = False
    if GREETER_ETC_CFG.is_file():
        try:
            cfg_uses = GREETER_SESSION_BIN in GREETER_ETC_CFG.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            pass
    if cfg_uses:
        print(msg("doctor_ok", text(f"greetd 配置: 已使用 {GREETER_PKG}", f"greetd config: using {GREETER_PKG}")))
    else:
        print(msg("doctor_warn", text(
            f"greetd 配置未使用 {GREETER_PKG}（{_enable_hint('greeter')}）",
            f"greetd config does not use {GREETER_PKG} ({_enable_hint('greeter')})",
        )))
    if shutil.which("systemctl"):
        enabled = _proc_run_cmd(
            ["systemctl", "is-enabled", "greetd"], capture_output=True, check=False
        ).returncode == 0
        if enabled:
            print(msg("doctor_ok", text("greetd 服务: 已启用", "greetd service: enabled")))
        else:
            print(msg("doctor_warn", text("greetd 服务: 未启用", "greetd service: disabled")))


def _check_path_occlusion(env: object) -> None:
    """System mode only: warn if a user-territory link shadows the package."""
    if env.run_mode == "system":
        check_path_occlusion()


def _check_form_drift(env: object) -> None:
    """Warn if a plugin's active whole-axis form is no longer in repo or user forms.

    Lets users catch 'your kitty transparent form was removed upstream' even
    without running update — the dest is frozen, but doctor surfaces it.
    """
    for app in discover_config_items():
        active = read_active_form(app)
        if active == "default":
            continue
        if _find_form_src(app, active) is None:
            print(msg("doctor_warn", text(
                f"{app}: 活动形态 '{active}' 已不在仓库（~/.config/{app} 已冻结，未重新部署）",
                f"{app}: active form '{active}' is gone from the repo (~/.config/{app} frozen, not redeployed)",
            )))


# Ordered sections of health checks.
# Adding a check = write a function + append to the appropriate section list.
DOCTOR_SECTIONS = [
    ("doctor_sec_desktop", [
        _check_compositor,
        _check_wayland_session,
        _check_shell_provider,
        _check_nyxuri_shell_deps,
        _check_noctalia,
        _check_wallpapers,
    ]),
    ("doctor_sec_core", [
        _check_core_deps,
        _check_matugen,
        _check_scripts,
        _check_shell,
        _check_orbit,
        _check_eyecare,
        _check_scratchpad,
    ]),
    ("doctor_sec_hardware", [
        _check_audio,
        _check_brightness,
        _check_vm,
        _check_disk_space,
    ]),
    ("doctor_sec_services", [
        _check_portal_active,
        _check_portal_gtk,
        _check_portal_config,
    ]),
    ("doctor_sec_extensions", [
        _check_fisher,
        _check_fcitx_skin,
        _check_gtk_theme,
        _check_greeter,
        _check_path_occlusion,
        _check_form_drift,
    ]),
]


class _DoctorCollector:
    def __init__(self, target: object, *, color: bool = True, json_output: bool = False) -> None:
        self.target = target
        self.color = color
        self.json_output = json_output
        self.checks: List[dict] = []
        self.sections: List[dict] = []
        self.current_section: Optional[str] = None
        self.current_label = ""
        self.current_check: Optional[str] = None
        self._current_entries: List[dict] = []
        self._buffer = ""
        self.ok = 0
        self.warn = 0
        self.err = 0
        self.info = 0

    def _emit(self, text: str) -> None:
        if self.json_output or self.target is None:
            return
        if not self.color:
            text = ANSI_ESCAPE_RE.sub("", text)
        self.target.write(text)

    def write(self, s: str) -> int:
        if not isinstance(s, str):
            s = str(s)
        self._buffer += s
        while "\n" in self._buffer:
            line, self._buffer = self._buffer.split("\n", 1)
            self._consume_line(line + "\n")
        return len(s)

    def flush(self) -> None:
        if self._buffer:
            line = self._buffer
            self._buffer = ""
            self._consume_line(line)
        if self.target is not None and hasattr(self.target, "flush"):
            self.target.flush()

    def _consume_line(self, line: str) -> None:
        if self.current_check is not None:
            parsed = self._parse_entry(line.rstrip("\r\n"))
            if parsed is not None:
                self._current_entries.append(parsed)
        self._emit(line)

    def _parse_entry(self, raw: str) -> Optional[dict]:
        stripped = ANSI_ESCAPE_RE.sub("", raw).strip()
        if not stripped:
            return None
        match = re.match(r"^\[(✓|!|✗|•)\]\s*(.*)$", stripped)
        if match:
            mark = match.group(1)
            severity = {"✓": "ok", "!": "warn", "✗": "error", "•": "info"}[mark]
            message = match.group(2).strip()
        else:
            severity = "info"
            message = stripped
        if not message:
            return None
        label, sep, detail = message.partition(": ")
        if not sep:
            label, detail = message, ""
        return {
            "severity": severity,
            "label": label.strip(),
            "detail": detail.strip(),
            "message": message,
        }

    def begin_section(self, section_id: str, label: str) -> None:
        self.current_section = section_id
        self.current_label = label

    def begin_check(self, name: str) -> None:
        self.current_check = name
        self._current_entries = []

    def end_check(self, name: str) -> None:
        entries = self._current_entries
        self._current_entries = []
        self.current_check = None
        base = name[7:] if name.startswith("_check_") else name
        total = len(entries)
        for index, entry in enumerate(entries, start=1):
            severity = entry["severity"]
            if severity == "ok":
                self.ok += 1
            elif severity == "warn":
                self.warn += 1
            elif severity == "error":
                self.err += 1
            else:
                self.info += 1
            self.checks.append({
                "id": base if total == 1 else f"{base}.{index}",
                "check": name,
                "section": self.current_section or "",
                "severity": severity,
                "label": entry["label"],
                "detail": entry["detail"],
                "message": entry["message"],
            })

    def end_section(self) -> None:
        section_id = self.current_section or ""
        ids = [entry["id"] for entry in self.checks if entry["section"] == section_id]
        self.sections.append({"id": section_id, "label": self.current_label, "checks": ids})
        self.current_section = None


def _plain_section_label(raw: str) -> str:
    plain = ANSI_ESCAPE_RE.sub("", str(raw or "")).strip()
    return re.sub(r"^::\s*\[\d+/\d+\]\s*", "", plain).strip()


def run_doctor(*, json_output: bool = False, color: Optional[bool] = None, strict: bool = False) -> dict:
    """Execute comprehensive system health diagnosis."""
    env = get_env()
    stream = sys.stdout
    if color is None:
        try:
            is_tty = bool(stream.isatty())
        except (OSError, ValueError, AttributeError):
            is_tty = False
        color = is_tty and not os.environ.get("NO_COLOR")
    collector = _DoctorCollector(None if json_output else stream, color=bool(color), json_output=json_output)
    orig_stdout = sys.stdout
    sys.stdout = collector
    try:
        if not json_output:
            collector.write(msg("running_doctor") + "\n")
        for sec_key, checks in DOCTOR_SECTIONS:
            section_label = _plain_section_label(msg(sec_key))
            section_id = sec_key[11:] if sec_key.startswith("doctor_sec_") else sec_key
            collector.begin_section(section_id, section_label)
            if not json_output:
                collector.write(msg(sec_key) + "\n")
            for check in checks:
                collector.begin_check(check.__name__)
                try:
                    check(env)
                except subprocess.TimeoutExpired:
                    # One stalled probe must not kill the whole diagnosis.
                    collector.write(msg("doctor_warn", msg("check_probe_timeout")) + "\n")
                except Exception as exc:  # boundary: isolate individual doctor check failures
                    collector.write(msg("doctor_warn", text(f"检查项异常: {check.__name__} ({exc})",
                                                              f"Check raised: {check.__name__} ({exc})")) + "\n")
                finally:
                    collector.end_check(check.__name__)
            collector.end_section()
        collector.flush()
        exit_code = 1 if (collector.err > 0 or (strict and collector.warn > 0)) else 0
        if not json_output:
            collector.write(f"\n{msg('doctor_summary_tally', collector.ok, collector.warn, collector.err)}\n")
            collector.write(msg("all_done") + "\n")
            collector.write(msg("reboot_hint") + "\n")
    finally:
        sys.stdout = orig_stdout
    payload = {
        "schemaVersion": 1,
        "generatedAt": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "ok": exit_code == 0,
        "strict": bool(strict),
        "exit_code": exit_code,
        "summary": {
            "ok": collector.ok,
            "warn": collector.warn,
            "error": collector.err,
            "info": collector.info,
            "total": len(collector.checks),
        },
        "sections": collector.sections,
        "checks": collector.checks,
    }
    log_msg("INFO", "System Doctor executed")
    return payload


def run_cmd(cmd: List[str], timeout: int = 15) -> Optional[subprocess.CompletedProcess]:
    """Run a command with timeout; return None if binary missing or command fails."""
    if not shutil.which(cmd[0]):
        return None
    try:
        return _proc_run_cmd(cmd, capture_output=True, text=True, check=False, env={**os.environ, "LC_ALL": "C"}, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return None


def _read_log_tail(path: Path, max_lines: int, missing_text: str, error_text: str = "") -> str:
    if not path.is_file():
        return missing_text
    try:
        return "\n".join(path.read_text(encoding="utf-8", errors="ignore").splitlines()[-max_lines:])
    except OSError:
        return error_text or missing_text


def _read_os_pretty_name() -> str:
    os_release = Path("/etc/os-release")
    if not os_release.is_file():
        return "Linux"
    for line in os_release.read_text(encoding="utf-8", errors="ignore").splitlines():
        if line.startswith("PRETTY_NAME="):
            return line.split("=", 1)[1].strip('"\'')
    return "Linux"


def _format_tool_versions(tools_to_check: set, version_results: dict) -> str:
    tool_lines = []
    for cmd in sorted(tools_to_check):
        res = version_results.get(cmd) if shutil.which(cmd) else None
        if not res:
            tool_lines.append(f"{cmd}: NOT INSTALLED")
            continue
        if cmd == "wpctl":
            ver = next((l for l in res.stdout.splitlines() if "libwireplumber" in l.lower()), "")
            if not ver:
                wp_fallback = run_cmd(["pacman", "-Q", "wireplumber"])
                ver = wp_fallback.stdout.strip() if wp_fallback else "installed"
        elif cmd == "mpvpaper":
            ver = res.stdout.splitlines()[0] if res.stdout.strip() else "installed"
        else:
            ver = res.stdout.splitlines()[0] if res.stdout.strip() else (res.stderr.splitlines()[0] if res.stderr.strip() else "installed")
        tool_lines.append(f"{cmd}: {ver}")
    return "\n".join(tool_lines)


def _format_daemon_status(results: dict) -> str:
    daemon_lines = []
    noct_res = results.get("noctalia_status")
    if noct_res:
        daemon_lines.append(f"--- {THEME_ENGINE} status ---")
        daemon_lines.append(noct_res.stdout.strip() if noct_res.returncode == 0 else f"{THEME_ENGINE} daemon not responding")
    portal_res = results.get("portal_status")
    if portal_res:
        daemon_lines.append("\n--- Desktop portal status ---")
        daemon_lines.append("\n".join(portal_res.stdout.splitlines()[:10]) if portal_res.stdout.strip() else "xdg-desktop-portal service check failed")
    return "\n".join(daemon_lines)


def _format_health_checks(env: object, results: dict) -> str:
    health_lines = []
    portal_gtk_res = results.get("portal_gtk")
    if portal_gtk_res:
        health_lines.append(f"xdg-desktop-portal-gtk: {'installed' if portal_gtk_res.returncode == 0 else 'NOT INSTALLED'}")
    df_res = results.get("df_home")
    if df_res:
        lines = df_res.stdout.strip().splitlines()
        if len(lines) >= 2:
            health_lines.append(f"home free space: {lines[1].split()[3]}")
    if shutil.which("fcitx5") or (env.config_dir / "fcitx5" / "conf" / "classicui.conf").is_file():
        health_lines.append(f"fcitx5 nyxmellow: {'enabled' if _plugin_state('fcitx5-rime') == 'enabled' else 'NOT enabled'}")
    return "\n".join(health_lines)


def _mask_home(text: str, home: Path) -> str:
    value = ANSI_ESCAPE_RE.sub("", str(text or ""))
    candidates = {str(home), str(Path.home())}
    for candidate in sorted((item for item in candidates if len(item) > 1), key=len, reverse=True):
        value = value.replace(candidate, "~")
    return re.sub(r"/home/[^/\s\"'`]+", "~", value)


def _redact_sensitive(text: str, home: Path) -> str:
    value = _mask_home(text, home)
    value = re.sub(r"(https?://)[^/\s:@]+:[^/\s@]+@", r"\1***@", value)
    value = re.sub(
        r"(?i)\b([A-Z0-9_]*(?:TOKEN|SECRET|PASSWORD|PASSWD|API_KEY|COOKIE|AUTH)[A-Z0-9_]*)\s*[=:]\s*(\S+)",
        r"\1=***",
        value,
    )
    return value


def _bounded_text(text: str, home: Path, *, max_lines: int = 40, max_chars: int = 4000, line_chars: int = 240, keep_tail: bool = True) -> str:
    lines = _redact_sensitive(text, home).splitlines()
    if max_lines > 0:
        selected = lines[-max_lines:] if keep_tail else lines[:max_lines]
    else:
        selected = lines
    clipped = [line[:line_chars] for line in selected]
    joined = "\n".join(clipped)
    if len(joined) > max_chars:
        joined = joined[: max(0, max_chars - 16)].rstrip() + "\n... (truncated)"
    return joined


def _format_shell_bug_logs(
    env: object,
    shell_bridge: object,
    running_name: str,
    startup: Optional[dict],
    diagnostics: Optional[dict],
    diagnostics_reason: str,
    session_log_path: Path,
    tail: list[str],
) -> list[str]:
    home: Path = env.home  # type: ignore[attr-defined]
    record_text = json.dumps(startup, ensure_ascii=False, indent=2) if startup else f"No startup record found at {shell_bridge.startup_record_path()}"  # type: ignore[attr-defined]
    if isinstance(diagnostics, dict) and diagnostics.get("status") != "unavailable":
        diag_text = json.dumps(diagnostics, ensure_ascii=False, indent=2)
    else:
        reason = diagnostics_reason or (str(diagnostics.get("reason")) if isinstance(diagnostics, dict) and diagnostics.get("reason") else ("diagnostics IPC did not respond" if running_name == "nyxuri-shell" else "Nyxuri Shell is not running or IPC did not respond"))
        diag_text = json.dumps({"available": False, "reason": reason}, ensure_ascii=False, indent=2)
    log_text = "\n".join(tail) if tail else ("(empty)" if session_log_path.is_file() else f"No session log found at {session_log_path}")
    return [
        "", "### Last Startup Record", "", "```json",
        _bounded_text(record_text, home, max_lines=60, max_chars=3000, line_chars=300, keep_tail=False),
        "```", "", "### Shell Diagnostics (Sanitized)", "", "```json",
        _bounded_text(diag_text, home, max_lines=120, max_chars=6000, line_chars=300, keep_tail=False),
        "```", "", "### Shell Session Log (Last 20 Lines)", "", "```text",
        _bounded_text(log_text, home, max_lines=20, max_chars=3000), "```", "",
    ]


def _collect_shell_bug_section(env: object) -> str:
    from nyxuri.host import shell as shell_bridge
    from nyxuri.host.shell_paths import is_qs_rs_bin, resolve_qs_bin

    active = store.active_shell()
    qs_bin = resolve_qs_bin()
    runtime_line = (
        f"{'qs-rs' if is_qs_rs_bin(qs_bin) else 'quickshell'} ({qs_bin})"
        if qs_bin
        else "missing"
    )
    runtime = diagnostics = None
    diagnostics_reason = ""
    try:
        running_name, running_pid = shell_bridge.probe_running_shell()
    except (OSError, ValueError, RuntimeError):
        running_name, running_pid = "unknown", None
    if running_name == "nyxuri-shell" and running_pid:
        try:
            runtime = shell_bridge.probe_nyxuri_shell_runtime(running_pid)
        except (OSError, ValueError, RuntimeError):
            runtime = None
        if runtime is not None:
            try:
                diagnostics = shell_bridge.probe_nyxuri_shell_diagnostics(running_pid)
            except (OSError, ValueError, RuntimeError):
                diagnostics = None
        elif not qs_bin:
            diagnostics_reason = "IPC did not respond (qs-rs/qs not found)"
    startup = shell_bridge.read_startup_record()
    issue = shell_bridge.startup_record_issue(startup, active=active, running_name=running_name or None)
    lines = ["## 10. Nyxuri Shell", "", f"- **Active Shell**: {active}", f"- **Shell Runtime**: {runtime_line}", f"- **Running Instance**: {(running_name or 'none') + (f' (PID {running_pid})' if running_pid else '')}"]
    if isinstance(runtime, dict):
        lines.append(f"- **Startup Stage**: {runtime.get('stage', 'unknown')}")
        if str(runtime.get("failure_reason") or "").strip():
            lines.append(f"- **Failure Reason**: {str(runtime.get('failure_reason')).strip()}")
        units = runtime.get("units") or {}
        if isinstance(units, dict) and "loaded" in units and "declared" in units:
            lines.append(f"- **Units Loaded**: {units['loaded']}/{units['declared']}")
        tripped = [f"{e.get('unit', '?')} ({e.get('reason', '?')})" for e in (runtime.get("tripped_units") or []) if isinstance(e, dict)] if isinstance(runtime.get("tripped_units"), list) else []
        if tripped:
            lines.append("- **Tripped Units**: " + ", ".join(tripped))
    else:
        lines.append("- **Startup Stage**: unavailable (not running or IPC did not respond)")
    if issue:
        lines.append(f"- **Startup Issue**: {issue.get('severity')} — {issue.get('message')}")
        if issue.get("log_path"):
            lines.append(f"- **Startup Log**: {issue['log_path']}")
        if issue.get("next_steps"):
            lines.append("- **Next Steps**: " + "; ".join(issue["next_steps"]))
    lines.extend(_format_shell_bug_logs(env, shell_bridge, running_name, startup, diagnostics, diagnostics_reason, shell_bridge.shell_log_path("nyxuri-shell"), shell_bridge.read_shell_log_tail("nyxuri-shell", max_lines=20)))
    return "\n".join(lines)


def _probe_bug_report_commands(env: object, active_comp: object, outputs_cmd: Optional[list[str]]) -> tuple[set[str], dict[str, object], dict[str, object]]:
    tools_to_check = {get_main_wm(), THEME_ENGINE, "fish", "starship", "kitty", "mpvpaper", "wpctl", "ddcutil", "brightnessctl", active_comp.id}  # type: ignore[attr-defined]
    version_cmds: dict[str, list[str]] = {}
    for cmd in tools_to_check:
        if shutil.which(cmd):
            version_cmds[cmd] = ["wireplumber", "--version"] if cmd == "wpctl" else (["pacman", "-Q", "mpvpaper", "mpvpaper-git"] if cmd == "mpvpaper" else [cmd, "--version"])
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        futures = {
            "lspci": pool.submit(run_cmd, ["lspci"]),
            "journalctl": pool.submit(run_cmd, ["journalctl", "--user", "-n", "30", "--no-pager"]),
            "noctalia_status": pool.submit(run_cmd, [THEME_ENGINE, "msg", "status"]),
            "portal_status": pool.submit(run_cmd, ["systemctl", "--user", "status", "xdg-desktop-portal"]),
            "df_home": pool.submit(run_cmd, ["df", "-h", str(env.home)]),  # type: ignore[attr-defined]
            "portal_gtk": pool.submit(run_cmd, ["pacman", "-Qq", "xdg-desktop-portal-gtk"]),
        }
        if outputs_cmd:
            futures["compositor_outputs"] = pool.submit(run_cmd, outputs_cmd)
        vfuts = {cmd: pool.submit(run_cmd, vc) for cmd, vc in version_cmds.items()}
        return tools_to_check, {k: f.result() for k, f in futures.items()}, {k: f.result() for k, f in vfuts.items()}


def generate_bug_report() -> Optional[Path]:
    """Generate a clean, standardized Markdown bug report aggregating system state."""
    print(msg("generating_report"))
    env = get_env()
    env.state_dir.mkdir(parents=True, exist_ok=True)
    report_file = env.state_dir / f"nyxuri-bug-report-{datetime.datetime.now().strftime('%Y%m%d_%H%M%S')}.md"
    active_comp = get_compositor()
    outputs_cmd = list(active_comp.outputs_cmd) if active_comp.outputs_cmd else None
    tools_to_check, results, version_results = _probe_bug_report_commands(env, active_comp, outputs_cmd)
    gpu_info, gpu_devices = "Unknown", "Unknown"
    lspci_res = results.get("lspci")
    if lspci_res is not None and lspci_res.returncode == 0:  # type: ignore[attr-defined]
        gpu_devices = classify_gpu_devices(lspci_res.stdout)  # type: ignore[attr-defined]
        gpu_lines = [ln for ln in lspci_res.stdout.splitlines() if any(t in ln for t in ("VGA", "3D", "Display"))]  # type: ignore[attr-defined]
        if gpu_lines:
            gpu_info = "\n".join(gpu_lines)
    if outputs_cmd and "compositor_outputs" in results:
        comp_res = results["compositor_outputs"]
        displays = comp_res.stdout.strip() if comp_res and comp_res.returncode == 0 and comp_res.stdout.strip() else f"{' '.join(outputs_cmd)} failed"  # type: ignore[attr-defined]
    else:
        displays = f"{active_comp.display_name} (outputs probe not defined)"
    hook_log_path = Path(os.environ.get("XDG_STATE_HOME", str(env.home / ".local" / "state"))) / THEME_ENGINE / "hook.log"
    hook_log = _read_log_tail(hook_log_path, 20, missing_text=f"No hook.log found at {hook_log_path}", error_text=f"Failed to read {hook_log_path}")
    jres = results.get("journalctl")
    journal = (jres.stdout.strip() or "journalctl log access unavailable") if jres else "journalctl not available"  # type: ignore[attr-defined]
    report = (
        f"# {PROJECT_NAME} Diagnostic Bug Report\n\n"
        f"- **Generated At**: {datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n"
        f"- **{PROJECT_NAME} Version**: {env.version}\n- **Running Mode**: {env.mode_label} ({env.repo_dir})\n\n"
        f"## 1. System Information\n\n- **OS**: {_read_os_pretty_name()}\n- **Kernel**: {platform.release()}\n"
        f"- **Architecture**: {platform.machine()}\n- **Desktop**: {os.environ.get('XDG_CURRENT_DESKTOP', 'Unknown')} ({os.environ.get('XDG_SESSION_TYPE', 'Unknown')})\n"
        f"- **Shell**: {os.environ.get('SHELL', 'Unknown')}\n\n"
        f"## 2. Hardware & GPU\n\nPCI device classification: {gpu_devices} (not the active rendering GPU)\n\n```text\n{gpu_info}\n```\n\n"
        f"## 3. Connected Displays\n\n```text\n{displays}\n```\n\n"
        f"## 4. Installed Tool Versions\n\n```text\n{_format_tool_versions(tools_to_check, version_results)}\n```\n\n"
        f"## 5. Daemon & Service Status\n\n```text\n{_format_daemon_status(results)}\n```\n\n"
        f"## 6. {PROJECT_NAME} Health Checks\n\n```text\n{_format_health_checks(env, results)}\n```\n\n"
        f"## 7. Noctalia Hook Log (Last 20 Lines)\n\n```text\n{hook_log}\n```\n\n"
        f"## 8. Systemd User Journal (Last 30 Lines)\n\n```text\n{journal}\n```\n\n"
        f"## 9. {PROJECT_NAME} Installer Log (Last 30 Lines)\n\n```text\n{_read_log_tail(env.state_dir / 'install.log', 30, missing_text='No log found.')}\n```\n\n"
        f"{_collect_shell_bug_section(env)}\n"
    )
    atomic_write_text(report_file, _redact_sensitive(report, env.home), mode=0o600)
    print(msg("report_done", str(report_file)))
    log_msg("INFO", f"Exported diagnostic bug report to {report_file}")
    return report_file
