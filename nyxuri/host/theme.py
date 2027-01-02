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
import concurrent.futures
import datetime
import fcntl
import json
import os
import shutil
import sys
from pathlib import Path

from nyxuri.system.env import get_env, get_env_var, log_msg, timed_run
from nyxuri.system import ask
from nyxuri.system.compositors import detect_preferred_wm, get_compositor
from nyxuri.system.shell_config import load_shell_config
from nyxuri.state.store import active_shell
from nyxuri.host import qsipc
from nyxuri.host.shell_paths import resolve_qs_bin

PROBE_TIMEOUT = 0.8
GSETTINGS_TIMEOUT = 1.0
NOCTALIA_READ_TIMEOUT = 0.8
NOCTALIA_SET_TIMEOUT = 1.5
IPC_TIMEOUT = 1.0


def _session_bus_available() -> bool:
    if os.environ.get("DBUS_SESSION_BUS_ADDRESS", "").strip():
        return True
    candidates = [Path("/run/user") / str(os.getuid()) / "bus"]
    runtime = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if runtime:
        candidates.append(Path(runtime) / "bus")
    return any(path.exists() for path in candidates)


def _scheme_to_mode(raw: str) -> "str | None":
    value = str(raw or "").lower()
    if "prefer-light" in value:
        return "light"
    if "prefer-dark" in value:
        return "dark"
    return None


def _probe_gsettings_mode() -> dict:
    if not shutil.which("gsettings"):
        return {"state": "unavailable", "value": None, "scheme": "unknown", "detail": "gsettings not found"}
    if not _session_bus_available():
        return {"state": "skipped", "value": None, "scheme": "unknown", "detail": "no session bus"}
    res = timed_run(["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"], GSETTINGS_TIMEOUT,
                    capture_output=True, text=True, check=False)
    if res is None:
        return {"state": "error", "value": None, "scheme": "unknown", "detail": "gsettings probe timed out"}
    if res.returncode != 0:
        return {"state": "error", "value": None, "scheme": "unknown", "detail": "gsettings probe failed"}
    scheme = res.stdout.strip().strip("'") or "unknown"
    value = _scheme_to_mode(scheme)
    return {"state": "ok" if value else "unknown", "value": value, "scheme": scheme, "detail": scheme}


def _probe_noctalia_mode() -> dict:
    if not shutil.which("noctalia"):
        return {"state": "unavailable", "value": None, "detail": "noctalia not found"}
    if not _session_bus_available():
        return {"state": "skipped", "value": None, "detail": "no session bus"}
    res = timed_run(["noctalia", "msg", "theme-mode-get"], NOCTALIA_READ_TIMEOUT,
                    capture_output=True, text=True, check=False)
    if res is None:
        return {"state": "error", "value": None, "detail": "noctalia probe timed out"}
    if res.returncode != 0:
        return {"state": "unavailable", "value": None, "detail": "noctalia daemon did not respond"}
    value = res.stdout.strip()
    if value in ("dark", "light"):
        return {"state": "ok", "value": value, "detail": value}
    return {"state": "unknown", "value": None, "detail": f"unexpected mode: {value or 'empty'}"}


def _probe_nyxuri_mode() -> dict:
    value = nyxuri_shell_ipc(["theme", "status"], timeout=IPC_TIMEOUT)
    if value in ("dark", "light"):
        return {"state": "ok", "value": value, "detail": value}
    return {"state": "unknown", "value": None, "detail": "Nyxuri Shell IPC did not respond"}


def _safe_probe(probe: object) -> dict:
    try:
        return probe()
    except Exception as exc:  # boundary: isolate individual theme probe callbacks
        return {"state": "error", "value": None, "detail": str(exc)}


def _collect_probes() -> dict:
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        futures = {
            "nyxuri": pool.submit(_safe_probe, _probe_nyxuri_mode),
            "noctalia": pool.submit(_safe_probe, _probe_noctalia_mode),
            "gsettings": pool.submit(_safe_probe, _probe_gsettings_mode),
        }
        return {key: future.result() for key, future in futures.items()}


def _config_mode() -> "str | None":
    try:
        data = load_shell_config()
        mode = data.get("theme", {}).get("mode")
    except (OSError, ValueError, KeyError, AttributeError, TypeError):
        return None
    return mode if mode in ("dark", "light") else None


def mode_from_system() -> str:
    try:
        current_shell = active_shell()
    except (OSError, ValueError, RuntimeError):
        current_shell = "noctalia"
    probes = _collect_probes()
    nyxuri_mode = probes["nyxuri"].get("value")
    noctalia_mode = probes["noctalia"].get("value")
    gsettings_mode = probes["gsettings"].get("value")
    if current_shell == "nyxuri-shell":
        if nyxuri_mode in ("dark", "light"):
            return nyxuri_mode
        config_mode = _config_mode()
        if config_mode in ("dark", "light"):
            return config_mode
        if noctalia_mode in ("dark", "light"):
            return noctalia_mode
        if gsettings_mode in ("dark", "light"):
            return gsettings_mode
    else:
        if noctalia_mode in ("dark", "light"):
            return noctalia_mode
        if nyxuri_mode in ("dark", "light"):
            return nyxuri_mode
        if gsettings_mode in ("dark", "light"):
            return gsettings_mode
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


def noctalia_set(mode: str) -> bool:
    """Hand an absolute mode to Noctalia; False when it cannot answer.

    A failed ``theme-mode-set`` doubles as the liveness probe — no separate
    ``msg status`` round trip is spent before the write.
    """
    if not shutil.which("noctalia"):
        return False
    res = timed_run(["noctalia", "msg", "theme-mode-set", mode], NOCTALIA_SET_TIMEOUT, capture_output=True, text=True, check=False)
    return res is not None and res.returncode == 0


def _noctalia_toggle() -> "str | None":
    """Toggle Noctalia by absolute set; returns the landed mode, or None."""
    if not shutil.which("noctalia"):
        return None
    res = timed_run(["noctalia", "msg", "theme-mode-get"], NOCTALIA_READ_TIMEOUT, capture_output=True, text=True, check=False)
    if res is None or res.returncode != 0:
        return None
    current = res.stdout.strip()
    if current not in ("dark", "light"):
        return None
    target = "light" if current == "dark" else "dark"
    return target if noctalia_set(target) else None


def nyxuri_shell_dir() -> Path | None:
    """Resolve the running Nyxuri Shell tree from a live process or its binary."""
    try:
        from nyxuri.host.shell_paths import _shell_dir_from_bin, resolve_custom_bin, running_shell_dir
    except ImportError:
        return None
    try:
        live = running_shell_dir()
    except (OSError, ValueError, RuntimeError):
        live = None
    if live is not None:
        return Path(live)
    try:
        resolved = resolve_custom_bin()
    except (OSError, ValueError, RuntimeError):
        return None
    if not resolved:
        return None
    return _shell_dir_from_bin(resolved)


def nyxuri_shell_ipc(args: "list[str]", timeout: float = 1.5) -> "str | None":
    """Call the Nyxuri Shell IPC over Unix socket; None when unavailable."""
    if len(args) < 2:
        return None
    shell_dir = nyxuri_shell_dir()
    if shell_dir is None:
        return None
    try:
        _is_void, value = qsipc.exchange(
            str(shell_dir), args[0], args[1], list(args[2:]), timeout=timeout, display=""
        )
        return value.strip() if isinstance(value, str) else ""
    except qsipc.Failed:
        return None
    except qsipc.Unavailable as exc:
        message = str(exc)
        if "no live instance" in message or "No such file or directory" in message:
            return None
    except qsipc.Fallback:
        pass
    except (OSError, RuntimeError, ValueError):
        return None
    qs_bin = resolve_qs_bin()
    if not qs_bin:
        return None
    res = timed_run([qs_bin, "-p", str(shell_dir), "ipc", "call", *args], timeout,
                    capture_output=True, text=True, check=False)
    if res is not None and res.returncode == 0:
        return res.stdout.strip()
    return None


def _nyxuri_shell_toggle() -> "str | None":
    """Toggle the Nyxuri Shell by absolute set; returns the landed mode.

    A successful ``theme status`` read doubles as the liveness probe, so the
    toggle costs exactly two IPC calls with no sleep-and-read-back window.
    """
    current = nyxuri_shell_ipc(["theme", "status"])
    if current not in ("dark", "light"):
        return None
    target = "light" if current == "dark" else "dark"
    if nyxuri_shell_ipc(["theme", "set", target]) is not None:
        return target
    return None


def propagate(mode: str, toggle: bool) -> "tuple[str, str | None]":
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
        current_shell = active_shell()
    except (OSError, ValueError, RuntimeError):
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
        if nyxuri_shell_ipc(["theme", "set", mode]) is not None:
            return "nyxuri-shell", mode
        if noctalia_set(mode):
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
    if noctalia_set(mode):
        return "noctalia", mode
    if nyxuri_shell_ipc(["theme", "set", mode]) is not None:
        return "nyxuri-shell", mode
    return "none", mode


def _reload_compositor(comp: object, timeout: int = 3) -> bool:
    if comp and comp.reload_argv and shutil.which(comp.reload_argv[0]):
        res = timed_run(list(comp.reload_argv), timeout, capture_output=True, text=True, check=False)
        return res is not None and res.returncode == 0
    return False


def status(json_output: bool = False) -> int:
    try:
        current_shell = active_shell()
    except (OSError, ValueError, RuntimeError):
        current_shell = "noctalia"
    probes = _collect_probes()
    gsettings_probe = probes["gsettings"]
    scheme = str(gsettings_probe.get("scheme") or "unknown")
    noctalia_mode = probes["noctalia"].get("value")
    nyxuri_mode = probes["nyxuri"].get("value")
    mode = "unknown"
    source = "none"
    if current_shell == "nyxuri-shell":
        if nyxuri_mode in ("dark", "light"):
            mode, source = nyxuri_mode, "nyxuri-shell"
        else:
            config_mode = _config_mode()
            if config_mode in ("dark", "light"):
                mode, source = config_mode, "config"
            elif noctalia_mode in ("dark", "light"):
                mode, source = noctalia_mode, "noctalia"
            elif gsettings_probe.get("value") in ("dark", "light"):
                mode, source = gsettings_probe["value"], "gsettings"
    else:
        if noctalia_mode in ("dark", "light"):
            mode, source = noctalia_mode, "noctalia"
        elif nyxuri_mode in ("dark", "light"):
            mode, source = nyxuri_mode, "nyxuri-shell"
        elif gsettings_probe.get("value") in ("dark", "light"):
            mode, source = gsettings_probe["value"], "gsettings"
    available = mode in ("dark", "light")
    active_probe = probes["nyxuri"] if current_shell == "nyxuri-shell" else probes["noctalia"]
    warnings = []
    if active_probe.get("state") != "ok":
        detail = str(active_probe.get("detail") or "").strip()
        warning = f"{current_shell} theme probe {active_probe.get('state', 'failed')}"
        if detail:
            warning += f": {detail}"
        warnings.append(warning)
    if not available:
        warnings.append("no theme source responded; effective mode is unknown")
    degraded = bool(warnings)
    noctalia_label = noctalia_mode if noctalia_mode in ("dark", "light") else "unknown"
    nyxuri_label = nyxuri_mode if nyxuri_mode in ("dark", "light") else "unknown"
    payload = {
        "schemaVersion": 1,
        "generatedAt": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "scheme": scheme,
        "noctalia": noctalia_label,
        "nyxuri": nyxuri_label,
        "mode": mode,
        "available": available,
        "degraded": degraded,
        "source": source,
        "active_shell": current_shell,
        "sources": {
            "gsettings": {
                "state": gsettings_probe.get("state", "unknown"),
                "detail": gsettings_probe.get("detail", ""),
            },
            "noctalia": probes["noctalia"],
            "nyxuri": probes["nyxuri"],
        },
        "warnings": warnings,
    }
    if json_output:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return 0
    print(f"Current Scheme: {scheme} | Noctalia Mode: {noctalia_label} | Nyxuri Mode: {nyxuri_label}")
    for warning in warnings:
        print(f"[!] {warning}")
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
            print("[!] Another theme sync is already running; try again shortly.", file=sys.stderr)
            return 1

        channel = "none"
        current: str
        if mode == "toggle":
            channel, landed = propagate("", True)
            if landed in ("dark", "light"):
                current = landed
            else:
                current = mode_from_system()
                current = "light" if current == "dark" else "dark"
        elif mode in ("dark", "light"):
            current = mode
            channel, _ = propagate(mode, False)
        else:
            current = mode_from_system()
        current = "light" if current == "light" else "dark"
        dark = current == "dark"
        scheme_val = "prefer-dark" if dark else "prefer-light"
        gtk = get_env_var("GTK_THEME_DARK" if dark else "GTK_THEME_LIGHT", "adw-gtk3-dark" if dark else "adw-gtk3")
        if shutil.which("gsettings") and _session_bus_available():
            timed_run(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", scheme_val], GSETTINGS_TIMEOUT, check=False, capture_output=True)
            timed_run(["gsettings", "set", "org.gnome.desktop.interface", "gtk-theme", gtk], GSETTINGS_TIMEOUT, check=False, capture_output=True)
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
            timed_run(["pkill", "-SIGUSR1", "-x", "kitty"], 1, check=False, capture_output=True)

        # Reload the currently active compositor
        active_comp = get_compositor(detect_preferred_wm())
        _reload_compositor(active_comp, timeout=1.5)

        origin = os.environ.get("NYXURI_THEME_SOURCE") or "cli"
        log_msg("INFO", f"theme sync: requested={mode} landed={current} channel={channel} source={origin}")

        if (sys.stdout.isatty() or not ask.owns_tty()) and mode != "sync":
            channel_label = {"noctalia": "shell: noctalia",
                             "nyxuri-shell": "shell: nyxuri",
                             "shell-initiated": "shell: nyxuri (initiator)",
                             "none": "shell: none running"}.get(channel, channel)
            print(f"Theme synced to: {current} (Scheme: {scheme_val}, GTK: {gtk}, {channel_label})")
        return 0
