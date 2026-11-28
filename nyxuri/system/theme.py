"""Desktop theme synchronization without a shell-script dependency.

Propagation order: Noctalia IPC (when its daemon answers), then the Nyxuri
Shell ``theme`` IPC (when a running instance is resolvable), then system-level
sync only. Toggles are absolute: read the owning shell's mode once, invert
locally, set the absolute value — never blind-toggle plus sleep-and-read-back.
When the running shell spawned this process (``NYXURI_THEME_SOURCE=shell``,
set by UiPreferences.systemThemeWriter) the shell IPC leg is skipped
entirely: the initiator already applied the mode, so the round trip would be
a guaranteed same-value no-op. Every child call captures stderr so a dead
daemon can never leak a raw ``error:`` line into interactive output; the
final summary line states the channel that received the change.
"""

import configparser
import fcntl
import os
import shutil
import sys
from pathlib import Path

from nyxuri.system.env import get_env, get_env_var, timed_run


def _mode_from_system() -> str:
    try:
        from nyxuri.state.store import active_shell
        current_shell = active_shell()
    except Exception:
        current_shell = "noctalia"

    if current_shell == "nyxuri-shell":
        res = _nyxuri_shell_ipc(["theme", "status"])
        if res in ("dark", "light"):
            return res
        try:
            cfg_toml = get_env().config_dir / "nyxuri" / "config.toml"
            if cfg_toml.is_file():
                import tomllib
                with cfg_toml.open("rb") as f:
                    data = tomllib.load(f)
                    mode = data.get("theme", {}).get("mode")
                    if mode in ("dark", "light"):
                        return mode
            cfg_file = get_env().config_dir / "nyxuri" / "config.json"
            if cfg_file.is_file():
                import json
                with cfg_file.open("r", encoding="utf-8") as f:
                    data = json.load(f)
                    mode = data.get("theme", {}).get("mode")
                    if mode in ("dark", "light"):
                        return mode
        except Exception:
            pass

    if shutil.which("noctalia"):
        res = timed_run(["noctalia", "msg", "theme-mode-get"], 3, capture_output=True, text=True, check=False)
        if res is not None and res.returncode == 0:
            val = res.stdout.strip()
            if val in ("dark", "light"):
                return val

    if current_shell != "nyxuri-shell":
        res = _nyxuri_shell_ipc(["theme", "status"])
        if res in ("dark", "light"):
            return res

    if shutil.which("gsettings"):
        res = timed_run(["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"], 5, capture_output=True, text=True, check=False)
        if res is not None and res.returncode == 0:
            out = res.stdout.lower()
            if "prefer-light" in out:
                return "light"
            if "prefer-dark" in out:
                return "dark"
    return get_env_var("DEFAULT_MODE", "dark")


def _write_ini(path: Path, key: str, value: str) -> None:
    parser = configparser.ConfigParser(interpolation=None)
    parser.optionxform = str
    if path.is_file():
        try:
            parser.read(path, encoding="utf-8")
        except (configparser.Error, UnicodeDecodeError) as exc:
            print(f"[!] settings.ini unreadable ({exc}); rewriting from scratch: {path}", file=sys.stderr)
            try:
                shutil.copy2(path, path.with_suffix(path.suffix + ".bak"))
            except OSError:
                pass
            parser = configparser.ConfigParser(interpolation=None)
            parser.optionxform = str
    if not parser.has_section("Settings"):
        parser.add_section("Settings")
    parser.set("Settings", key, value)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    with tmp.open("w", encoding="utf-8") as handle:
        parser.write(handle)
    os.replace(tmp, path)


def _noctalia_set(mode: str) -> bool:
    """Hand an absolute mode to Noctalia; False when it cannot answer.

    A failed ``theme-mode-set`` doubles as the liveness probe — no separate
    ``msg status`` round trip is spent before the write.
    """
    if not shutil.which("noctalia"):
        return False
    res = timed_run(["noctalia", "msg", "theme-mode-set", mode], 3, capture_output=True, text=True, check=False)
    return res is not None and res.returncode == 0


def _noctalia_toggle() -> "str | None":
    """Toggle Noctalia by absolute set; returns the landed mode, or None."""
    if not shutil.which("noctalia"):
        return None
    res = timed_run(["noctalia", "msg", "theme-mode-get"], 3, capture_output=True, text=True, check=False)
    if res is None or res.returncode != 0:
        return None
    current = res.stdout.strip()
    if current not in ("dark", "light"):
        return None
    target = "light" if current == "dark" else "dark"
    return target if _noctalia_set(target) else None


def _nyxuri_shell_dir() -> Path | None:
    """Resolve the running Nyxuri Shell tree from a live process or its binary."""
    try:
        from nyxuri.system.shell import resolve_custom_bin, running_shell_dir
    except Exception:
        return None
    try:
        live = running_shell_dir()
    except Exception:
        live = None
    if live is not None:
        return Path(live)
    try:
        resolved = resolve_custom_bin()
    except Exception:
        return None
    if not resolved:
        return None
    binary = Path(resolved).resolve()
    for candidate in (binary.parent, binary.parent.parent):
        if (candidate / "shell.qml").is_file():
            return candidate
    return None


def _nyxuri_shell_ipc(args: "list[str]", timeout: float = 3.0) -> "str | None":
    """Call the Nyxuri Shell IPC; None when qs, the binary, or IPC is absent."""
    if not shutil.which("qs"):
        return None
    shell_dir = _nyxuri_shell_dir()
    if shell_dir is None:
        return None
    res = timed_run(["qs", "-p", str(shell_dir), "ipc", "call", *args], timeout,
                    capture_output=True, text=True, check=False)
    if res is not None and res.returncode == 0:
        return res.stdout.strip()
    return None


def _nyxuri_shell_toggle() -> "str | None":
    """Toggle the Nyxuri Shell by absolute set; returns the landed mode.

    A successful ``theme status`` read doubles as the liveness probe, so the
    toggle costs exactly two IPC calls with no sleep-and-read-back window.
    """
    current = _nyxuri_shell_ipc(["theme", "status"])
    if current not in ("dark", "light"):
        return None
    target = "light" if current == "dark" else "dark"
    if _nyxuri_shell_ipc(["theme", "set", target]) is not None:
        return target
    return None


def _propagate(mode: str, toggle: bool) -> "tuple[str, str | None]":
    """Hand the mode change to the shell that owns the runtime theme.

    Returns ``(channel, landed_mode)``: the channel name for feedback
    ("noctalia", "nyxuri-shell", "shell-initiated" or "none") and the mode
    that channel landed on. Set callers pass ``mode`` in and get it back;
    toggle callers get the absolute result, or None when no channel answered
    and the caller must derive the flip locally.
    """
    if not toggle and os.environ.get("NYXURI_THEME_SOURCE") == "shell":
        # The running shell spawned us (UiPreferences.systemThemeWriter) and
        # already applied the mode in-process; an IPC round trip back into it
        # would be a guaranteed same-value no-op. System-level sync only.
        return "shell-initiated", mode

    try:
        from nyxuri.state.store import active_shell
        current_shell = active_shell()
    except Exception:
        current_shell = "noctalia"

    if current_shell == "nyxuri-shell":
        if toggle:
            landed = _nyxuri_shell_toggle()
            if landed is not None:
                return "nyxuri-shell", landed
            landed = _noctalia_toggle()
            if landed is not None:
                return "noctalia", landed
            return "none", None
        if _nyxuri_shell_ipc(["theme", "set", mode]) is not None:
            return "nyxuri-shell", mode
        if _noctalia_set(mode):
            return "noctalia", mode
        return "none", mode
    if toggle:
        landed = _noctalia_toggle()
        if landed is not None:
            return "noctalia", landed
        landed = _nyxuri_shell_toggle()
        if landed is not None:
            return "nyxuri-shell", landed
        return "none", None
    if _noctalia_set(mode):
        return "noctalia", mode
    if _nyxuri_shell_ipc(["theme", "set", mode]) is not None:
        return "nyxuri-shell", mode
    return "none", mode


def _reload_compositor(comp, timeout: int = 3) -> bool:
    if comp and comp.reload_argv and shutil.which(comp.reload_argv[0]):
        res = timed_run(list(comp.reload_argv), timeout, capture_output=True, text=True, check=False)
        return res is not None and res.returncode == 0
    return False


def _sync_glow_layout(current: str) -> None:
    """Swap the fixed-glow niri layout for the active mode, then reload niri.

    Only runs when the glow form is active (state truth) and the per-mode
    layout file exists; identical bytes are a no-op.
    """
    from nyxuri.system.compositors import detect_preferred_wm
    if detect_preferred_wm() != "niri":
        return

    env = get_env()
    try:
        from nyxuri.deploy.forms import read_active_form
        if read_active_form("niri") != "glow":
            return
    except Exception:
        return
    niri_dir = env.config_dir / "niri"
    source = niri_dir / f"layout-{current}.kdl"
    dest = niri_dir / "layout.kdl"
    if not source.is_file():
        return
    if dest.is_file() and dest.read_bytes() == source.read_bytes():
        return
    tmp = dest.with_name(f".layout.kdl.{os.getpid()}.tmp")
    tmp.write_bytes(source.read_bytes())
    os.replace(tmp, dest)


def status() -> int:
    scheme = "unknown"
    if shutil.which("gsettings"):
        res = timed_run(["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"], 5, capture_output=True, text=True, check=False)
        if res is not None and res.returncode == 0:
            scheme = res.stdout.strip().strip("'") or "unknown"
    noctalia_mode = "unknown"
    if shutil.which("noctalia"):
        res = timed_run(["noctalia", "msg", "theme-mode-get"], 5, capture_output=True, text=True, check=False)
        if res is not None and res.returncode == 0:
            noctalia_mode = res.stdout.strip() or "unknown"
    nyxuri_mode = _nyxuri_shell_ipc(["theme", "status"]) or "unknown"
    print(f"Current Scheme: {scheme} | Noctalia Mode: {noctalia_mode} | Nyxuri Mode: {nyxuri_mode}")
    return 0


def sync(mode: str = "sync") -> int:
    env = get_env()
    lock = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / f"nyxuri-{os.getuid()}-theme-sync.lock"
    try:
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock_handle = lock.open("w")
    except OSError:
        try:
            lock = env.state_dir / "theme-sync.lock"
            lock.parent.mkdir(parents=True, exist_ok=True)
            lock_handle = lock.open("w")
        except OSError:
            lock_handle = open(os.devnull, "w")
    with lock_handle as handle:
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return 0

        channel = "none"
        current: str
        if mode == "toggle":
            channel, landed = _propagate("", True)
            if landed in ("dark", "light"):
                current = landed
            else:
                current = _mode_from_system()
                current = "light" if current == "dark" else "dark"
        elif mode in ("dark", "light"):
            current = mode
            channel, _ = _propagate(mode, False)
        else:
            current = _mode_from_system()
        current = "light" if current == "light" else "dark"
        dark = current == "dark"
        scheme_val = "prefer-dark" if dark else "prefer-light"
        gtk = get_env_var("GTK_THEME_DARK" if dark else "GTK_THEME_LIGHT", "adw-gtk3-dark" if dark else "adw-gtk3")
        if shutil.which("gsettings"):
            timed_run(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", scheme_val], 5, check=False, capture_output=True)
            timed_run(["gsettings", "set", "org.gnome.desktop.interface", "gtk-theme", gtk], 5, check=False, capture_output=True)
        for version in ("gtk-3.0", "gtk-4.0"):
            path = env.config_dir / version / "settings.ini"
            _write_ini(path, "gtk-application-prefer-dark-theme", "true" if dark else "false")
            _write_ini(path, "gtk-theme-name", gtk)

        # Qt/Kvantum applications follow only when the theme is installed.
        kvantum = get_env_var("KVANTUM_DARK" if dark else "KVANTUM_LIGHT",
                                 "KvLibadwaitaDark" if dark else "KvLibadwaita")
        kvantum_config = env.config_dir / "Kvantum" / "kvantum.kvconfig"
        if kvantum and ((Path("/usr/share/Kvantum") / kvantum).is_dir() or (env.config_dir / "Kvantum" / kvantum).is_dir()):
            _write_ini(kvantum_config, "theme", kvantum)

        # Notify Kitty right after the toolkit writes so it flips in the same
        # beat as GTK apps instead of trailing the compositor reload.
        if shutil.which("pkill"):
            timed_run(["pkill", "-SIGUSR1", "-x", "kitty"], 2, check=False, capture_output=True)

        _sync_glow_layout(current)

        # Reload the currently active compositor
        from nyxuri.system.compositors import detect_preferred_wm, get_compositor
        active_comp = get_compositor(detect_preferred_wm())
        _reload_compositor(active_comp, timeout=2)

        from nyxuri.system import ask as _ask
        if (sys.stdout.isatty() or not _ask.owns_tty()) and mode != "sync":
            channel_label = {"noctalia": "shell: noctalia",
                             "nyxuri-shell": "shell: nyxuri",
                             "shell-initiated": "shell: nyxuri (initiator)",
                             "none": "shell: none running"}.get(channel, channel)
            print(f"Theme synced to: {current} (Scheme: {scheme_val}, GTK: {gtk}, {channel_label})")
        return 0
