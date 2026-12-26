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
from nyxuri.system.i18n import msg, text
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


def _check_compositor(env) -> None:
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

def _check_wayland_session(env) -> None:
    xdg_curr = os.environ.get("XDG_CURRENT_DESKTOP", "").lower()
    target_wm = session_wm(xdg_curr)
    sess_file = Path(f"/usr/share/wayland-sessions/{target_wm}.desktop")
    if sess_file.is_file():
        print(msg("doctor_ok", text(f"会话: {target_wm} Wayland 入口已注册", f"Session: {target_wm} Wayland entry is registered")))
    else:
        print(msg("doctor_warn", text(f"会话: 缺少 {sess_file}", f"Session: {sess_file} is missing")))

def _check_shell_provider(env) -> None:
    from nyxuri.host.shell import resolve_custom_bin

    current = store.active_shell()
    custom_bin = resolve_custom_bin() or store.custom_shell_bin() or get_env_var("CUSTOM_SHELL_BIN", "")
    binary_ready = bool(custom_bin and os.path.isfile(custom_bin) and os.access(custom_bin, os.X_OK))
    if current == "noctalia":
        if shutil.which(THEME_ENGINE):
            print(msg("doctor_ok", text("桌面外壳: 当前选用 Noctalia", "Desktop Shell: Noctalia active")))
        else:
            print(msg("doctor_warn", text("桌面外壳: 当前选用 Noctalia 但未在 PATH 中找到", "Desktop Shell: Noctalia selected but missing from PATH")))
    else:
        if binary_ready:
            print(msg("doctor_ok", text(f"桌面外壳: Nyxuri Shell ({custom_bin}) 可用", f"Desktop Shell: Nyxuri Shell ({custom_bin}) available")))
        else:
            print(msg("doctor_warn", text(
                f"桌面外壳: Nyxuri Shell ({custom_bin or '未配置'}) 不可执行，将回退 Noctalia",
                f"Desktop Shell: Nyxuri Shell ({custom_bin or 'not configured'}) not executable; will fallback to Noctalia",
            )))
    running_name = ""
    running_pid = None
    if os.environ.get("WAYLAND_DISPLAY"):
        from nyxuri.host.shell import (
            probe_nyxuri_shell_diagnostics,
            probe_nyxuri_shell_runtime,
            probe_running_shell,
            shell_ipc_dir,
            shell_log_path,
        )
        running_name, running_pid = probe_running_shell()
        if running_name == "nyxuri-shell" and running_pid:
            runtime = probe_nyxuri_shell_runtime(running_pid)
            if runtime is None:
                resolved = False
                try:
                    resolved = shell_ipc_dir(running_pid) is not None
                except Exception:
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
            else:
                stage = str(runtime.get("stage") or "unknown")
                failure_reason = str(runtime.get("failure_reason") or "").strip()
                tripped = runtime.get("tripped_units") or []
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
                if tripped:
                    summary = ", ".join(f"{u.get('unit', '?')} ({u.get('reason', '?')})" for u in tripped)
                    print(msg("doctor_warn", text(
                        f"桌面外壳熔断单元: {summary}",
                        f"Desktop Shell tripped units: {summary}",
                    )))
                diagnostics = probe_nyxuri_shell_diagnostics(running_pid)
                if isinstance(diagnostics, dict) and diagnostics.get("status") != "unavailable":
                    services = diagnostics.get("services") or []
                    unhealthy = [
                        entry for entry in services
                        if isinstance(entry, dict) and entry.get("state") in ("restarting", "tripped")
                    ]
                    if unhealthy:
                        summary = ", ".join(
                            f"{entry.get('id', '?')} ({entry.get('state')}, restarts {entry.get('restarts')}/{entry.get('maxRestarts')})"
                            for entry in unhealthy
                        )
                        level = "doctor_err" if any(entry.get("state") == "tripped" for entry in unhealthy) else "doctor_warn"
                        print(msg(level, text(
                            f"桌面外壳服务健康: {summary}",
                            f"Desktop Shell service health: {summary}",
                        )))
                    rejected = [
                        entry for entry in diagnostics.get("errors") or []
                        if isinstance(entry, dict) and str(entry.get("source") or "").startswith("plugin:")
                    ]
                    if rejected:
                        summary = "; ".join(
                            f"{str(entry.get('source') or '').split(':', 1)[-1]}: {entry.get('message', '')}"
                            for entry in rejected
                        )
                        print(msg("doctor_warn", text(
                            f"桌面外壳插件被拒绝: {summary}",
                            f"Desktop Shell rejected plugins: {summary}",
                        )))
        if current == "nyxuri-shell" and running_name != "nyxuri-shell":
            print(msg("doctor_err", text(
                f"桌面外壳: 当前设置为 Nyxuri Shell，但运行的是 {running_name or 'none'}（下一步: nyxuri shell status / nyxuri shell switch nyxuri-shell；日志: {shell_log_path('nyxuri-shell')}）",
                f"Desktop Shell: Nyxuri Shell is selected but the running shell is {running_name or 'none'} (next: nyxuri shell status / nyxuri shell switch nyxuri-shell; log: {shell_log_path('nyxuri-shell')})",
            )))
        elif current == "noctalia" and running_name == "nyxuri-shell":
            print(msg("doctor_err", text(
                "桌面外壳: 当前设置为 Noctalia，但 Nyxuri Shell 正在运行（下一步: nyxuri shell switch noctalia）",
                "Desktop Shell: Noctalia is selected but Nyxuri Shell is running (next: nyxuri shell switch noctalia)",
            )))
        elif current == "noctalia" and running_name == "none":
            print(msg("doctor_warn", text(
                "桌面外壳: 当前选用 Noctalia，但未检测到运行中的外壳",
                "Desktop Shell: Noctalia is selected but no running shell was detected",
            )))
        elif current == "noctalia" and running_name == "noctalia" and running_pid:
            print(msg("doctor_ok", text(
                f"桌面外壳运行态: noctalia (PID {running_pid})",
                f"Desktop Shell runtime: noctalia (PID {running_pid})",
            )))
    from nyxuri.host.shell import read_startup_record, startup_record_issue
    startup = read_startup_record()
    issue = startup_record_issue(startup, active=current, running_name=running_name)
    if issue:
        message = str(issue.get("message") or "")
        if issue.get("log_path"):
            message += f" (log: {issue['log_path']})"
        if issue.get("hint"):
            message += f"; next: {issue['hint']}"
        level = "doctor_err" if issue.get("severity") == "error" else "doctor_warn"
        print(msg(level, text(
            f"桌面外壳上次启动: {message}",
            f"Desktop Shell last startup: {message}",
        )))

def _check_noctalia(env) -> None:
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
        except Exception:
            print(msg("doctor_err", text(f"{THEME_ENGINE}: 守护进程未运行", f"{THEME_ENGINE}: daemon is not running")))

def _check_wallpapers(env) -> None:
    wp_dir = get_pics_dir() / "Wallpapers"
    if wp_dir.is_dir():
        print(msg("doctor_ok", text(f"壁纸目录: {wp_dir}", f"Wallpapers: {wp_dir}")))
    else:
        print(msg("doctor_err", text(f"壁纸目录不存在: {wp_dir}", f"Wallpapers directory is missing: {wp_dir}")))

def _check_core_deps(env) -> None:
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

def _check_matugen(env) -> None:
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


def _check_nyxuri_shell_deps(env) -> None:
    """Check core runtime packages required when nyxuri-shell is the active shell."""
    from nyxuri.host.shell import NYXURI_SHELL_REQUIRED_PACKAGES, missing_nyxuri_shell_packages

    if store.active_shell() != "nyxuri-shell":
        return
    missing = missing_nyxuri_shell_packages()
    if missing:
        joined = " ".join(missing)
        print(msg("doctor_err", text(
            f"Nyxuri Shell 缺少运行依赖: {joined}（请运行 sudo pacman -S {joined}）",
            f"Nyxuri Shell missing runtime dependencies: {joined} (run: sudo pacman -S {joined})",
        )))
        return
    print(msg("doctor_ok", text(
        f"Nyxuri Shell 核心运行依赖已就绪: {', '.join(NYXURI_SHELL_REQUIRED_PACKAGES)}",
        f"Nyxuri Shell core runtime dependencies installed: {', '.join(NYXURI_SHELL_REQUIRED_PACKAGES)}",
    )))


def _check_scripts(env) -> None:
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

def _check_eyecare(env) -> None:
    if shutil.which("wlsunset"):
        print(msg("doctor_ok", text("护眼模式: wlsunset 已安装", "Eye Care: wlsunset is installed")))
    else:
        print(msg("doctor_warn", text("护眼模式: 缺少 wlsunset", "Eye Care: wlsunset is missing")))

def _check_scratchpad(env) -> None:
    if shutil.which("tmux"):
        print(msg("doctor_ok", text("Scratchpad: tmux 已安装", "Scratchpad: tmux is installed")))
    else:
        print(msg("doctor_warn", text("Scratchpad: 缺少 tmux", "Scratchpad: tmux is missing")))

def _check_orbit(env) -> None:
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
                except Exception:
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
    except Exception:
        print(msg("doctor_warn", text("Orbit: 缺少 GtkLayerShell Python 绑定", "Orbit: GtkLayerShell Python bindings are missing")))

def _check_shell(env) -> None:
    curr_shell = os.environ.get("SHELL", "")
    if "fish" in curr_shell:
        print(msg("doctor_ok", text(f"默认 Shell: fish ({curr_shell})", f"Default shell: fish ({curr_shell})")))
    else:
        current = curr_shell or text("未知", "Unknown")
        print(msg("doctor_warn", text(
            f"默认 Shell: {current}；可运行 chsh -s /usr/bin/fish 切换",
            f"Default shell: {current}; use chsh -s /usr/bin/fish to switch",
        )))

def _check_fisher(env) -> None:
    if (env.config_dir / "fish" / "fish_plugins").is_file():
        print(msg("doctor_ok", text("Fisher: fish_plugins 已部署", "Fisher: fish_plugins is deployed")))
    else:
        print(msg("doctor_warn", text("Fisher: 缺少 ~/.config/fish/fish_plugins", "Fisher: ~/.config/fish/fish_plugins is missing")))

def _check_audio(env) -> None:
    if shutil.which("wpctl"):
        print(msg("doctor_ok", text("音频控制: wpctl (WirePlumber) 可用", "Audio Control: wpctl (WirePlumber) is available")))
    else:
        print(msg("doctor_warn", text("音频控制: 缺少 wpctl", "Audio Control: wpctl is missing")))

def _check_brightness(env) -> None:
    if shutil.which("ddcutil") or shutil.which("brightnessctl"):
        print(msg("doctor_ok", text("亮度控制: ddcutil / brightnessctl 可用", "Brightness Control: ddcutil / brightnessctl is available")))
    else:
        print(msg("doctor_warn", text("亮度控制: 缺少 ddcutil 和 brightnessctl", "Brightness Control: ddcutil and brightnessctl are missing")))

def _check_portal_active(env) -> None:
    portal_active = False
    if shutil.which("systemctl"):
        try:
            res = subprocess.run(["systemctl", "--user", "is-active", "xdg-desktop-portal"], capture_output=True, check=False, timeout=10)
            portal_active = res.returncode == 0
        except Exception:
            pass
    if not portal_active:
        try:
            res = subprocess.run(["pgrep", "-f", "xdg-desktop-portal"], capture_output=True, check=False, timeout=10)
            portal_active = res.returncode == 0
        except Exception:
            pass
    if portal_active:
        print(msg("doctor_ok", text("桌面门户: xdg-desktop-portal 正在运行", "Desktop Portal: xdg-desktop-portal is active")))
    else:
        print(msg("doctor_warn", text("桌面门户: xdg-desktop-portal 未运行", "Desktop Portal: xdg-desktop-portal is not active")))

def _check_portal_gtk(env) -> None:
    if shutil.which("pacman"):
        try:
            res = subprocess.run(["pacman", "-Qq", "xdg-desktop-portal-gtk"], capture_output=True, check=False, timeout=10)
            if res.returncode == 0:
                print(msg("doctor_ok", text("桌面门户: xdg-desktop-portal-gtk 后端已安装", "Desktop Portal: xdg-desktop-portal-gtk backend is installed")))
            else:
                print(msg("doctor_warn", text("桌面门户: 缺少 xdg-desktop-portal-gtk", "Desktop Portal: xdg-desktop-portal-gtk is missing")))
        except Exception:
            pass

def _check_portal_config(env) -> None:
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

def _check_disk_space(env) -> None:
    try:
        res = subprocess.run(["df", "-k", "--output=avail", str(env.home)], capture_output=True, text=True, check=False, timeout=10)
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
    except Exception:
        pass

def _plugin_state(uid: str) -> str:
    """State of one plugin ('enabled' / 'disabled' / '' when never switched)."""
    rec = store.get_plugin(uid)
    return (rec or {}).get("state", "")


def _check_fcitx_skin(env) -> None:
    if shutil.which("fcitx5") or (env.config_dir / "fcitx5" / "conf" / "classicui.conf").is_file():
        if _plugin_state("fcitx5-rime") == "enabled":
            print(msg("doctor_ok", text("Fcitx5: NyxMellow 皮肤已启用", "Fcitx5: NyxMellow skin is enabled")))
        else:
            print(msg("doctor_warn", text(
                f"Fcitx5: {FCITX_THEME} 皮肤未启用（{_enable_hint('fcitx5-rime')}）",
                f"Fcitx5: {FCITX_THEME} skin not enabled ({_enable_hint('fcitx5-rime')})",
            )))

def _check_gtk_theme(env) -> None:
    rendered = False
    registered = False
    for gtk_dir in ("gtk-3.0", "gtk-4.0"):
        css = env.config_dir / gtk_dir / "gtk.css"
        if css.is_file():
            try:
                if "@define-color accent_bg_color" in css.read_text(encoding="utf-8", errors="ignore"):
                    rendered = True
                    continue
            except Exception:
                pass
    noctalia_conf = env.config_dir / "noctalia" / "noctalia-config.toml"
    if noctalia_conf.is_file():
        try:
            content = noctalia_conf.read_text(encoding="utf-8", errors="ignore")
            registered = "theme.templates.user.nyxuri_gtk3" in content or "theme.templates.user.nyxmellow" in content
        except Exception:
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
        except Exception:
            pass
    if (targets_adw or rendered or registered) and not adw_installed:
        print(msg("doctor_warn", text(
            f"GTK 主题: 缺少 adw-gtk-theme（GTK3 应用将回退原生 Adwaita，请{_enable_hint('theme')} 补齐）",
            f"GTK theme: adw-gtk-theme is missing (GTK3 apps fallback to default Adwaita; {_enable_hint('theme')})",
        )))

def _check_vm(env) -> None:
    if shutil.which("lspci"):
        try:
            res = subprocess.run(["lspci"], capture_output=True, text=True, check=False, env={**os.environ, "LC_ALL": "C"}, timeout=10)
            if re.search(r"VMware|VirtualBox|QEMU|Virtio", res.stdout, re.IGNORECASE):
                print(msg("doctor_warn", text("检测到虚拟机。请确保 VM 设置中已启用 3D 图形加速", "Virtual Machine detected. Ensure 3D Graphics Acceleration is enabled in VM settings")))
        except Exception:
            pass

def _check_greeter(env) -> None:
    """Greeter state: session binary + /etc/greetd usage + service enabled."""
    if shutil.which(GREETER_SESSION_BIN):
        print(msg("doctor_ok", text(f"{GREETER_PKG}: 已安装", f"{GREETER_PKG}: installed")))
    else:
        print(msg("doctor_warn", text(f"{GREETER_PKG}: 未安装", f"{GREETER_PKG}: not installed")))
    cfg_uses = False
    if GREETER_ETC_CFG.is_file():
        try:
            cfg_uses = GREETER_SESSION_BIN in GREETER_ETC_CFG.read_text(encoding="utf-8", errors="ignore")
        except Exception:
            pass
    if cfg_uses:
        print(msg("doctor_ok", text(f"greetd 配置: 已使用 {GREETER_PKG}", f"greetd config: using {GREETER_PKG}")))
    else:
        print(msg("doctor_warn", text(
            f"greetd 配置未使用 {GREETER_PKG}（{_enable_hint('greeter')}）",
            f"greetd config does not use {GREETER_PKG} ({_enable_hint('greeter')})",
        )))
    if shutil.which("systemctl"):
        enabled = subprocess.run(
            ["systemctl", "is-enabled", "greetd"], capture_output=True, check=False
        ).returncode == 0
        if enabled:
            print(msg("doctor_ok", text("greetd 服务: 已启用", "greetd service: enabled")))
        else:
            print(msg("doctor_warn", text("greetd 服务: 未启用", "greetd service: disabled")))


def _check_path_occlusion(env) -> None:
    """System mode only: warn if a user-territory link shadows the package."""
    if env.run_mode == "system":
        check_path_occlusion()


def _check_form_drift(env) -> None:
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
    def __init__(self, target, *, color: bool = True, json_output: bool = False):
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

    def write(self, s: str):
        if not isinstance(s, str):
            s = str(s)
        self._buffer += s
        while "\n" in self._buffer:
            line, self._buffer = self._buffer.split("\n", 1)
            self._consume_line(line + "\n")
        return len(s)

    def flush(self):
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
        except Exception:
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
                except Exception as exc:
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


def run_cmd(cmd: List[str], timeout: int = 15):
    """Run a command with timeout; return None if binary missing or command fails."""
    if not shutil.which(cmd[0]):
        return None
    try:
        return subprocess.run(cmd, capture_output=True, text=True, check=False, env={**os.environ, "LC_ALL": "C"}, timeout=timeout)
    except Exception:
        return None


def _read_log_tail(path: Path, max_lines: int, missing_text: str, error_text: str = "") -> str:
    if not path.is_file():
        return missing_text
    try:
        return "\n".join(path.read_text(encoding="utf-8", errors="ignore").splitlines()[-max_lines:])
    except Exception:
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


def _format_health_checks(env, results: dict) -> str:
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


def _collect_shell_bug_section(env) -> str:
    from nyxuri.host import shell as shell_bridge

    active = store.active_shell()
    running_name = ""
    running_pid = None
    runtime = None
    diagnostics = None
    diagnostics_reason = ""
    try:
        running_name, running_pid = shell_bridge.probe_running_shell()
    except Exception:
        running_name, running_pid = "unknown", None
    if running_name == "nyxuri-shell" and running_pid:
        try:
            runtime = shell_bridge.probe_nyxuri_shell_runtime(running_pid)
        except Exception:
            runtime = None
        if runtime is not None:
            try:
                diagnostics = shell_bridge.probe_nyxuri_shell_diagnostics(running_pid)
            except Exception:
                diagnostics = None
        elif not shutil.which("qs"):
            diagnostics_reason = "IPC did not respond (qs not found in PATH)"
    startup = shell_bridge.read_startup_record()
    issue = shell_bridge.startup_record_issue(startup, active=active, running_name=running_name or None)
    session_log_path = shell_bridge.shell_log_path("nyxuri-shell")
    tail = shell_bridge.read_shell_log_tail("nyxuri-shell", max_lines=20)
    lines = ["## 10. Nyxuri Shell", ""]
    lines.append(f"- **Active Shell**: {active}")
    running_desc = running_name or "none"
    if running_pid:
        running_desc += f" (PID {running_pid})"
    lines.append(f"- **Running Instance**: {running_desc}")
    if isinstance(runtime, dict):
        lines.append(f"- **Startup Stage**: {runtime.get('stage', 'unknown')}")
        failure_reason = str(runtime.get("failure_reason") or "").strip()
        if failure_reason:
            lines.append(f"- **Failure Reason**: {failure_reason}")
        units = runtime.get("units") or {}
        if isinstance(units, dict) and "loaded" in units and "declared" in units:
            lines.append(f"- **Units Loaded**: {units['loaded']}/{units['declared']}")
        tripped = runtime.get("tripped_units") or []
        if isinstance(tripped, list) and tripped:
            lines.append("- **Tripped Units**: " + ", ".join(
                f"{entry.get('unit', '?')} ({entry.get('reason', '?')})" for entry in tripped if isinstance(entry, dict)
            ))
    else:
        lines.append("- **Startup Stage**: unavailable (not running or IPC did not respond)")
    if issue:
        lines.append(f"- **Startup Issue**: {issue.get('severity')} — {issue.get('message')}")
        if issue.get("log_path"):
            lines.append(f"- **Startup Log**: {issue['log_path']}")
        if issue.get("next_steps"):
            lines.append("- **Next Steps**: " + "; ".join(issue["next_steps"]))
    lines.extend(["", "### Last Startup Record", ""])
    if startup:
        record_text = json.dumps(startup, ensure_ascii=False, indent=2)
    else:
        record_text = f"No startup record found at {shell_bridge.startup_record_path()}"
    lines.extend(["```json", _bounded_text(record_text, env.home, max_lines=60, max_chars=3000, line_chars=300, keep_tail=False), "```", ""])
    lines.extend(["### Shell Diagnostics (Sanitized)", ""])
    if isinstance(diagnostics, dict) and diagnostics.get("status") != "unavailable":
        diagnostics_text = json.dumps(diagnostics, ensure_ascii=False, indent=2)
    else:
        reason = diagnostics_reason
        if not reason:
            if isinstance(diagnostics, dict) and diagnostics.get("reason"):
                reason = str(diagnostics.get("reason"))
            elif running_name == "nyxuri-shell":
                reason = "diagnostics IPC did not respond"
            else:
                reason = "Nyxuri Shell is not running or IPC did not respond"
        diagnostics_text = json.dumps({"available": False, "reason": reason}, ensure_ascii=False, indent=2)
    lines.extend(["```json", _bounded_text(diagnostics_text, env.home, max_lines=120, max_chars=6000, line_chars=300, keep_tail=False), "```", ""])
    lines.extend(["### Shell Session Log (Last 20 Lines)", ""])
    if tail:
        log_text = "\n".join(tail)
    elif session_log_path.is_file():
        log_text = "(empty)"
    else:
        log_text = f"No session log found at {session_log_path}"
    lines.extend(["```text", _bounded_text(log_text, env.home, max_lines=20, max_chars=3000), "```", ""])
    return "\n".join(lines)


def generate_bug_report() -> Optional[Path]:
    """Generate a clean, standardized Markdown bug report aggregating system state."""
    print(msg("generating_report"))
    env = get_env()
    env.state_dir.mkdir(parents=True, exist_ok=True)
    timestamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    report_file = env.state_dir / f"nyxuri-bug-report-{timestamp}.md"

    active_comp = get_compositor()
    outputs_cmd = list(active_comp.outputs_cmd) if active_comp.outputs_cmd else None

    version_cmds = {}
    tools_to_check = set((get_main_wm(), THEME_ENGINE, "fish", "starship", "kitty", "mpvpaper", "wpctl", "ddcutil", "brightnessctl", active_comp.id))
    for cmd in tools_to_check:
        if not shutil.which(cmd):
            continue
        if cmd == "wpctl":
            version_cmds[cmd] = ["wireplumber", "--version"]
        elif cmd == "mpvpaper":
            version_cmds[cmd] = ["pacman", "-Q", "mpvpaper", "mpvpaper-git"]
        else:
            version_cmds[cmd] = [cmd, "--version"]

    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        futures = {
            "lspci": pool.submit(run_cmd, ["lspci"]),
            "journalctl": pool.submit(run_cmd, ["journalctl", "--user", "-n", "30", "--no-pager"]),
            "noctalia_status": pool.submit(run_cmd, [THEME_ENGINE, "msg", "status"]),
            "portal_status": pool.submit(run_cmd, ["systemctl", "--user", "status", "xdg-desktop-portal"]),
            "df_home": pool.submit(run_cmd, ["df", "-h", str(env.home)]),
            "portal_gtk": pool.submit(run_cmd, ["pacman", "-Qq", "xdg-desktop-portal-gtk"]),
        }
        if outputs_cmd:
            futures["compositor_outputs"] = pool.submit(run_cmd, outputs_cmd)
        version_futures = {cmd: pool.submit(run_cmd, vc) for cmd, vc in version_cmds.items()}
        results = {key: fut.result() for key, fut in futures.items()}
        version_results = {cmd: fut.result() for cmd, fut in version_futures.items()}

    os_name = _read_os_pretty_name()
    compositor = os.environ.get("XDG_CURRENT_DESKTOP", "Unknown")
    session_type = os.environ.get("XDG_SESSION_TYPE", "Unknown")
    shell = os.environ.get("SHELL", "Unknown")

    gpu_info = "Unknown"
    gpu_devices = "Unknown"
    lspci_res = results.get("lspci")
    if lspci_res is not None and lspci_res.returncode == 0:
        gpu_devices = classify_gpu_devices(lspci_res.stdout)
        gpu_lines = [line for line in lspci_res.stdout.splitlines() if "VGA" in line or "3D" in line or "Display" in line]
        if gpu_lines:
            gpu_info = "\n".join(gpu_lines)

    displays = "Unknown"
    if outputs_cmd and "compositor_outputs" in results:
        comp_res = results.get("compositor_outputs")
        if comp_res:
            displays = comp_res.stdout.strip() if comp_res.returncode == 0 and comp_res.stdout.strip() else f"{' '.join(outputs_cmd)} failed"
    elif not outputs_cmd:
        displays = f"{active_comp.display_name} (outputs probe not defined)"

    tool_versions = _format_tool_versions(tools_to_check, version_results)
    daemon_status = _format_daemon_status(results)
    health_checks = _format_health_checks(env, results)

    hook_log_path = Path(os.environ.get("XDG_STATE_HOME", str(env.home / ".local" / "state"))) / THEME_ENGINE / "hook.log"
    hook_log = _read_log_tail(
        hook_log_path, 20,
        missing_text=f"No hook.log found at {hook_log_path}",
        error_text=f"Failed to read {hook_log_path}",
    )
    journal_res = results.get("journalctl")
    journal = "journalctl not available"
    if journal_res:
        journal = journal_res.stdout.strip() if journal_res.stdout.strip() else "journalctl log access unavailable"
    recent_log = _read_log_tail(env.state_dir / "install.log", 30, missing_text="No log found.")
    shell_section = _collect_shell_bug_section(env)

    report = (
        f"# {PROJECT_NAME} Diagnostic Bug Report\n\n"
        f"- **Generated At**: {datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n"
        f"- **{PROJECT_NAME} Version**: {env.version}\n"
        f"- **Running Mode**: {env.mode_label} ({env.repo_dir})\n\n"
        f"## 1. System Information\n\n"
        f"- **OS**: {os_name}\n"
        f"- **Kernel**: {platform.release()}\n"
        f"- **Architecture**: {platform.machine()}\n"
        f"- **Desktop**: {compositor} ({session_type})\n"
        f"- **Shell**: {shell}\n\n"
        f"## 2. Hardware & GPU\n\n"
        f"PCI device classification: {gpu_devices} (not the active rendering GPU)\n\n"
        f"```text\n{gpu_info}\n```\n\n"
        f"## 3. Connected Displays\n\n"
        f"```text\n{displays}\n```\n\n"
        f"## 4. Installed Tool Versions\n\n"
        f"```text\n{tool_versions}\n```\n\n"
        f"## 5. Daemon & Service Status\n\n"
        f"```text\n{daemon_status}\n```\n\n"
        f"## 6. {PROJECT_NAME} Health Checks\n\n"
        f"```text\n{health_checks}\n```\n\n"
        f"## 7. Noctalia Hook Log (Last 20 Lines)\n\n"
        f"```text\n{hook_log}\n```\n\n"
        f"## 8. Systemd User Journal (Last 30 Lines)\n\n"
        f"```text\n{journal}\n```\n\n"
        f"## 9. {PROJECT_NAME} Installer Log (Last 30 Lines)\n\n"
        f"```text\n{recent_log}\n```\n\n"
        f"{shell_section}\n"
    )

    report = _redact_sensitive(report, env.home)
    report_file.write_text(report, encoding="utf-8")
    try:
        os.chmod(report_file, 0o600)
    except OSError:
        pass
    print(msg("report_done", str(report_file)))
    log_msg("INFO", f"Exported diagnostic bug report to {report_file}")
    return report_file
