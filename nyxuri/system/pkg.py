"""Arch/AUR and Flatpak package backends, dependency detection, and package CLI."""

import json
from typing import Any, Callable, Iterable, List, Optional, Sequence, Tuple
import os
import re
import shutil
import subprocess
import sys
from functools import cached_property
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Protocol, Sequence

from nyxuri.system.env import AUR_DEPS, CORE_DEPS, timed_run
from nyxuri.system.i18n import msg
from nyxuri.system.proc import run_cmd
from nyxuri.system.ask import CheckboxEntry, CheckboxList, prompt_confirm, run_command
from nyxuri.system.width import pad_display

QUERY_TIMEOUT = 30
INSTALL_TIMEOUT = 1800
FLATHUB_REMOTE_URL = "https://dl.flathub.org/repo/flathub.remote"


def run(argv: list[str], *, capture: bool = False, timeout: int = INSTALL_TIMEOUT) -> Any:
    """Keep external failures and timeouts visible as ordinary exit codes."""
    try:
        if capture:
            result = run_cmd(argv, check=False, capture_output=True, text=True, timeout=timeout,
                             env={**os.environ, "LC_ALL": "C"})
        else:
            result = run_command(argv, timeout)
        if result.returncode >= 0:
            return result
        return subprocess.CompletedProcess(
            result.args, 128 - result.returncode, result.stdout, result.stderr,
        )
    except subprocess.TimeoutExpired:
        result = subprocess.CompletedProcess(argv, 124, "", f"Timed out after {timeout}s: {argv[0]}")
    except OSError as error:
        result = subprocess.CompletedProcess(argv, 127, "", str(error))
    if not capture:
        print(result.stderr, file=sys.stderr)
    return result


class PackageBackend(Protocol):
    name: str

    def available(self) -> bool: ...
    def preferred_manager(self) -> str: ...
    def command(self, action: str, packages: Sequence[str] = (), *, source: str = "repo",
                automatic: bool = False, manager: str | None = None) -> list[str]: ...
    def install(self, packages: Sequence[str], *, source: str = "repo",
                automatic: bool = True, manager: str | None = None) -> bool: ...
    def filter_missing(self, packages: Sequence[str]) -> list[str]: ...
    def installed_packages(self) -> set[str]: ...
    def satisfies(self, name: str) -> bool: ...
    def version(self, package: str) -> str | None: ...


class FlatpakBackend(Protocol):
    name: str

    def available(self) -> bool: ...
    def install(self, app_ids: Sequence[str]) -> bool: ...
    def installed_apps(self) -> set[str]: ...


def _probe(argv: list[str], timeout: int) -> Any:
    if not shutil.which(argv[0]):
        return None
    return timed_run(argv, timeout, capture_output=True, text=True, check=False,
                     env={**os.environ, "LC_ALL": "C"})


class ArchPackageBackend:
    name = "arch"

    def available(self) -> bool:
        return bool(shutil.which("pacman"))

    def preferred_manager(self) -> str:
        return aur_helper() or "pacman"

    def command(self, action: str, packages: Iterable[str] = (), *, source: str = "repo", automatic: bool = False,
                manager: str | None = None) -> list[str]:
        if isinstance(packages, str):
            packages = [packages]
        if action not in ("install", "remove", "upgrade") or source not in ("repo", "aur"):
            raise ValueError("Unsupported package operation")
        manager = manager or preferred_manager()
        if manager not in ("paru", "yay", "shelly", "pacman"):
            raise ValueError("Unsupported package manager")
        if source == "aur" and manager == "pacman":
            raise ValueError("AUR requires paru, yay or shelly")
        if manager == "shelly":
            verb = {"install": "install", "remove": "remove", "upgrade": "upgrade"}[action]
            kind = "all" if action == "upgrade" else "aur" if source == "aur" else "standard"
            argv = [manager, verb, kind]
            if automatic:
                argv.append("--no-confirm")
        else:
            argv = ["sudo", "pacman"] if manager == "pacman" else [manager]
            argv.append({"install": "-S", "remove": "-Rns", "upgrade": "-Syu"}[action])
            if action == "install" and automatic:
                argv.append("--needed")
            if automatic:
                argv.append("--noconfirm")
        argv.extend(packages)
        return argv

    def filter_missing(self, packages: Sequence[str]) -> list[str]:
        packages = list(packages)
        if not packages or not self.available():
            return packages
        targets = [(pkg, pkg.split("/", 1)[1] if "/" in pkg else pkg) for pkg in packages]
        query_names = [q for _, q in targets if q and not q.startswith("-")]
        if not query_names:
            return packages
        result = run(["pacman", "-T", "--", *query_names], capture=True, timeout=QUERY_TIMEOUT)
        if result.returncode == 0:
            return []
        if result.stdout and result.stdout.strip():
            missing = set(result.stdout.splitlines())
            return [pkg for pkg, q in targets if q in missing]
        return packages

    def install(self, packages: Iterable[str], *, source: str = "repo", automatic: bool = True, manager: Optional[str] = None) -> bool:
        if isinstance(packages, str):
            packages = [packages]
        packages = list(dict.fromkeys(packages))
        if not packages:
            return True
        resolved_manager = manager or preferred_manager()
        try:
            argv = command("install", packages, source=source,
                           manager=resolved_manager, automatic=automatic)
        except ValueError:
            return False
        if automatic:
            missing = filter_missing_packages(packages)
            if not missing:
                return True
            if len(missing) != len(packages):
                argv = command("install", missing, source=source,
                               manager=resolved_manager, automatic=automatic)
        return run(argv).returncode == 0

    def installed_packages(self) -> set[str]:
        result = _probe(["pacman", "-Qq"], 30)
        return set(result.stdout.split()) if result is not None and result.returncode == 0 else set()

    def satisfies(self, name: str) -> bool:
        if not name or name.startswith("-") or not self.available():
            return False
        result = _probe(["pacman", "-T", "--", name], 10)
        return result is not None and result.returncode == 0

    def version(self, package: str) -> str | None:
        result = run(["pacman", "-Qi", package], capture=True, timeout=QUERY_TIMEOUT)
        if result.returncode != 0:
            return None
        for line in result.stdout.splitlines():
            if line.startswith("Version"):
                return line.split(":", 1)[1].strip()
        return ""


class FlatpakCliBackend:
    name = "flatpak"

    def available(self) -> bool:
        return bool(shutil.which("flatpak"))

    def install(self, app_ids: Sequence[str]) -> bool:
        app_ids = list(dict.fromkeys(app_ids))
        if not app_ids:
            return True
        if not self.available():
            return False
        remote = run(["flatpak", "remote-add", "--system", "--if-not-exists", "flathub", FLATHUB_REMOTE_URL])
        if remote.returncode != 0:
            return False
        return run(["flatpak", "install", "--system", "--noninteractive", "flathub", *app_ids]).returncode == 0

    def installed_apps(self) -> set[str]:
        result = _probe(["flatpak", "list", "--system", "--app", "--columns=application"], 15)
        return set(result.stdout.split()) if result is not None and result.returncode == 0 else set()


_ARCH_BACKEND = ArchPackageBackend()
_FLATPAK_BACKEND = FlatpakCliBackend()


def _default_system_backend() -> PackageBackend:
    return _ARCH_BACKEND


def _default_flatpak_backend() -> FlatpakBackend:
    return _FLATPAK_BACKEND


def _is_cachyos() -> bool:
    return Path("/etc/cachyos-release").is_file()


def aur_helper() -> str | None:
    candidates = ("shelly", "paru", "yay") if _is_cachyos() else ("paru", "yay", "shelly")
    for name in candidates:
        if shutil.which(name) and run([name, "--version"], capture=True, timeout=10).returncode == 0:
            return name
    return None


def preferred_manager(*, backend: PackageBackend | None = None) -> str:
    return (backend or _default_system_backend()).preferred_manager()


def command(action: str, packages: Iterable[str] = (), *, source: str = "repo", automatic: bool = False,
            manager: str | None = None, backend: PackageBackend | None = None) -> list[str]:
    """Build backend arguments; no process or filesystem changes occur here."""
    return (backend or _default_system_backend()).command(
        action, packages, source=source, automatic=automatic, manager=manager)


def filter_missing_packages(packages: list[str], *,
                            backend: PackageBackend | None = None) -> list[str]:
    """Filter out packages already satisfied (name or `provides`) via `pacman -T`."""
    return (backend or _default_system_backend()).filter_missing(packages)


def install(packages: Iterable[str], *, source: str = "repo", manager: Optional[str] = None, automatic: bool = True,
            backend: PackageBackend | None = None) -> bool:
    if isinstance(packages, str):
        packages = [packages]
    packages = list(dict.fromkeys(packages))
    if not packages:
        return True
    return (backend or _default_system_backend()).install(
        packages, source=source, automatic=automatic, manager=manager)


def install_flatpaks(app_ids: Iterable[str], *, backend: FlatpakBackend | None = None) -> bool:
    if not app_ids:
        return True
    return (backend or _default_flatpak_backend()).install(list(dict.fromkeys(app_ids)))


# --- Dependency Detection Probe ---

class DependencyProbe:
    def __init__(self, *, system_backend: Optional[PackageBackend] = None,
                 flatpak_backend: Optional[FlatpakBackend] = None) -> None:
        self._system_backend = system_backend
        self._flatpak_backend = flatpak_backend

    def _system(self) -> PackageBackend:
        return self._system_backend if self._system_backend is not None else _default_system_backend()

    def _flatpak(self) -> FlatpakBackend:
        return self._flatpak_backend if self._flatpak_backend is not None else _default_flatpak_backend()

    def _query(self, executable: str, args: list[str], timeout: int) -> Optional[str]:
        result = _probe([executable, *args], timeout)
        return result.stdout if result is not None and result.returncode == 0 else ""

    @cached_property
    def packages(self) -> set[str]:
        return set(self._system().installed_packages())

    @cached_property
    def fonts(self) -> set[str]:
        return self._query("fc-list", [":", "family"], 15).lower()

    @cached_property
    def flatpaks(self) -> set[str]:
        return set(self._flatpak().installed_apps())

    def _pacman_satisfied(self, name: str) -> bool:
        return self._system().satisfies(name)

    def installed(self, name: str) -> bool:
        if name in self.packages:
            return True
        if self._pacman_satisfied(name):
            return True
        if name == "inotify-tools":
            return shutil.which("inotifywait") is not None
        if name in ("python-gobject", "gtk-layer-shell"):
            code = "import gi" if name == "python-gobject" else "import gi; gi.require_version('GtkLayerShell', '0.1')"
            result = timed_run([sys.executable, "-c", code], 10, capture_output=True, check=False)
            return result is not None and result.returncode == 0
        patterns = {"ttf-jetbrains-mono": "jetbrains mono", "ttf-jetbrains-mono-nerd": r"jetbrains.*nerd",
                    "noto-fonts-cjk": r"noto.*cjk", "ttf-material-symbols-variable": r"material symbols"}
        if name in patterns:
            return bool(re.search(patterns[name], self.fonts))
        return shutil.which(name) is not None


def check_all_deps() -> Dict[str, bool]:
    probe = DependencyProbe()
    return {dep: probe.installed(dep) for dep in CORE_DEPS}


def get_missing_deps() -> List[str]:
    return [dep for dep, installed in check_all_deps().items() if not installed]


def aur_helper_usable() -> Optional[str]:
    return aur_helper()


def ensure_aur_helper(*, auto_confirm: Optional[bool] = None) -> Optional[str]:
    """Bootstrap an AUR helper from official repositories only."""
    helper = aur_helper_usable()
    if helper:
        return helper

    if auto_confirm is False or (auto_confirm is None and not prompt_confirm("aur_bootstrap_prompt", "y")):
        print(msg("aur_bootstrap_skip"))
        return None

    print(msg("aur_bootstrap_start"))
    if not shutil.which("pacman"):
        print(msg("aur_bootstrap_failed"))
        return None

    candidates = ["shelly", "paru"] if _is_cachyos() else ["paru"]

    for cand in candidates:
        res = run(["pacman", "-Si", cand], capture=True, timeout=QUERY_TIMEOUT)
        if res.returncode == 0:
            print(msg("aur_bootstrap_repo"))
            if install([cand], manager="pacman"):
                helper = aur_helper_usable()
                if helper:
                    print(msg("aur_bootstrap_ok"))
                    return helper

    print(msg("aur_bootstrap_failed"))
    return None


def _pacman_pkg_version(pkg_name: str, *, backend: PackageBackend | None = None) -> Optional[str]:
    return (backend or _default_system_backend()).version(pkg_name)


def _parse_major_minor(version: str) -> Optional[tuple[int, int]]:
    clean_ver = re.sub(r'^[0-9]+:', '', version)
    clean_ver = re.sub(r'-.*$', '', clean_ver)
    clean_ver = re.sub(r'[^0-9.]', '', clean_ver)
    parts = clean_ver.split(".")
    try:
        major = int(parts[0]) if parts and parts[0].isdigit() else 0
        minor = int(parts[1]) if len(parts) > 1 and parts[1].isdigit() else 0
    except ValueError:
        return None
    return major, minor


def _mpvpaper_state(backend: PackageBackend | None = None) -> str:
    system = backend or _default_system_backend()
    if not system.available():
        return None
    git_version = _pacman_pkg_version("mpvpaper-git", backend=backend)
    if git_version is not None:
        return (git_version, None, None)
    if not shutil.which("mpvpaper"):
        return (None, None, None)
    version = _pacman_pkg_version("mpvpaper", backend=backend)
    return (None, version, _parse_major_minor(version) if version else None)


def probe_mpvpaper_leak(backend: PackageBackend | None = None) -> Optional[str]:
    """Return installed mpvpaper version if < 1.9 (leak-affected), else None."""
    state = _mpvpaper_state(backend)
    if state is None:
        return None
    _, version, parsed = state
    if not version:
        return None
    if parsed is None:
        return None
    major, minor = parsed
    if major > 1 or (major == 1 and minor >= 9):
        return None
    return version


def check_mpvpaper_leak(*, upgrade_choice: Optional[bool] = None, auto_aur: Optional[bool] = None,
                        backend: PackageBackend | None = None) -> None:
    """Check mpvpaper version for the OpenGL memory leak bug (< 1.9) and offer upgrade."""
    state = _mpvpaper_state(backend)
    if state is None:
        return
    git_ver, version, parsed = state
    if git_ver is not None:
        print(msg("mpvpaper_version_ok", f"git ({git_ver or 'unknown'})"))
        return

    if not version:
        return

    print(msg("checking_mpvpaper"))
    if parsed is None:
        return
    major, minor = parsed

    if major > 1 or (major == 1 and minor >= 9):
        print(msg("mpvpaper_version_ok", version))
    else:
        print(msg("mpvpaper_leak_warn", version))
        should_upgrade = (
            upgrade_choice
            if upgrade_choice is not None
            else prompt_confirm("mpvpaper_upgrade_prompt", "n", context=[msg("mpvpaper_leak_warn", version)])
        )
        if should_upgrade:
            mgr = aur_helper_usable()
            if not mgr:
                mgr = ensure_aur_helper(auto_confirm=auto_aur)
            if mgr:
                if install(["mpvpaper-git"], source="aur", manager=mgr, backend=backend):
                    print(msg("mpvpaper_upgrade_done"))
                else:
                    print(msg("err_mpvpaper_git_failed"))
            else:
                print(msg("mpvpaper_upgrade_skip"))
        else:
            print(msg("mpvpaper_upgrade_skip"))


def plugin_package_installer(
    plugin_id: str,
    missing: List[str],
    *,
    auto_aur: Optional[bool] = None,
    manifest_loader: Optional[Callable[[str], Any]] = None,
    backend: Optional[PackageBackend] = None,
    flatpak_backend: Optional[FlatpakBackend] = None,
) -> bool:
    """Installer injected into the engine by every surface (CLI/TUI)."""
    repo = missing
    aur: List[str] = []
    flat: List[str] = []
    if manifest_loader is not None:
        try:
            manifest = manifest_loader(plugin_id)
            repo = [p for p in missing if p in manifest.packages_repo]
            aur = [p for p in missing if p in manifest.packages_aur]
            flat = [p for p in missing if p in manifest.packages_flatpak]
        except Exception:  # boundary: optional manifest loader callback
            pass
    if flat:
        repo = repo + ["flatpak"]
    ok = install(repo, backend=backend) if repo else True
    if aur:
        helper = ensure_aur_helper(auto_confirm=auto_aur)
        if not helper:
            print(msg("aur_skip", ", ".join(aur)), file=sys.stderr)
            return False
        ok = install(aur, source="aur", manager=helper, backend=backend) and ok
    if flat:
        ok = install_flatpaks(flat, backend=flatpak_backend) and ok
    return bool(ok)


def install_selected_deps(
    selected_deps: List[str],
    *,
    auto_aur: Optional[bool] = None,
    upgrade_mpvpaper: Optional[bool] = None,
) -> bool:
    repo_pkgs = [name for name in selected_deps if name not in AUR_DEPS]
    aur_pkgs = [name for name in selected_deps if name in AUR_DEPS]
    ok = install(repo_pkgs)
    if aur_pkgs:
        helper = ensure_aur_helper(auto_confirm=auto_aur)
        if helper:
            ok = install(aur_pkgs, source="aur", manager=helper) and ok
        else:
            print(msg("aur_skip", ", ".join(aur_pkgs)))
            ok = False
    if "mpvpaper" in selected_deps:
        check_mpvpaper_leak(upgrade_choice=upgrade_mpvpaper, auto_aur=auto_aur)
    return ok


def build_dep_checklist(status_map: Dict[str, bool]) -> CheckboxList:
    """Build the shared core-dependency checkbox list for CLI and TUI."""
    entries = []
    for dep in CORE_DEPS:
        is_inst = status_map[dep]
        status_tag = msg("installed") if is_inst else msg("missing")
        label = f"{pad_display(dep, 24)} {status_tag}"
        entries.append(CheckboxEntry(key=dep, label=label, checked=not is_inst))
    return CheckboxList("dep_menu_title", entries)


def run_dep_menu_loop() -> bool:
    """Open interactive checkbox list for core dependencies."""
    if not sys.stdin.isatty():
        print(msg("interactive_terminal_required"), file=sys.stderr)
        return False

    chk = build_dep_checklist(check_all_deps())
    chosen = chk.run()
    if not chosen:
        return True
    print(msg("installing_selected"))
    return bool(install_selected_deps(chosen))


# --- CLI / FZF Search Adapter ---

def _print_result(result: Any) -> int:
    if result.stdout:
        print(result.stdout, end="" if result.stdout.endswith("\n") else "\n")
    if result.stderr:
        print(result.stderr, file=sys.stderr, end="" if result.stderr.endswith("\n") else "\n")
    return result.returncode


def _group_operands(operands: Sequence[str], available: Sequence[str]) -> dict[str, list[str]]:
    groups = {"repo": [], "aur": []}
    for operand in operands:
        if operand.startswith(("aur/", "repo/")):
            source, name = operand.split("/", 1)
        else:
            name = operand
            source = "repo" if name in available else "aur"
        if not name or name.startswith("-"):
            return None
        groups[source].append(name)
    return groups


def _run_groups(action: str, groups: dict[str, list[str]], manager: Optional[str]) -> int:
    for source, packages in groups.items():
        if not packages:
            continue
        try:
            argv = command(action, packages, source=source, manager=manager)
        except ValueError as error:
            print(str(error), file=sys.stderr)
            return 1
        result = run(argv)
        if result.returncode:
            return result.returncode
    return 0


def search(query: str) -> int:
    parts = query.strip().split(maxsplit=1)
    source = parts[0] if parts and parts[0] in ("aur", "pac", "repo") else "repo"
    keyword = (parts[1] if len(parts) > 1 else "") if parts and parts[0] in ("aur", "pac", "repo") else query.strip()
    if source == "aur":
        if not keyword:
            return 0
        manager = preferred_manager()
        if manager == "pacman":
            print("AUR search requires paru, yay or shelly", file=sys.stderr)
            return 1
        argv = ([manager, "search", "aur", "--json", "--", keyword] if manager == "shelly"
                else [manager, "-Ssq", "--aur", "--", keyword])
        result = run(argv, capture=True, timeout=QUERY_TIMEOUT)
        if result.returncode:
            return _print_result(result)
        if manager == "shelly":
            try:
                data = json.loads(result.stdout)
                if not isinstance(data, list):
                    raise ValueError("Expected an array")
                entries = data
                names = [entry["Name"] for entry in entries]
                if not all(isinstance(name, str) and name and not any(c.isspace() for c in name) for name in names):
                    raise ValueError("Invalid package name")
            except (ValueError, KeyError, TypeError):
                print("Invalid package search response from Shelly", file=sys.stderr)
                return 1
        else:
            names = result.stdout.splitlines()
        tag = "AUR"
    else:
        result = run(["pacman", "-Slq"], capture=True, timeout=QUERY_TIMEOUT)
        if result.returncode:
            return _print_result(result)
        names = [name for name in result.stdout.splitlines() if keyword.casefold() in name.casefold()]
        tag = "PAC"
    for name in dict.fromkeys(names):
        print(f"[{tag}] {name}")
    return 0


def main(args: list[str]) -> int:
    if not args or args[0] not in ("install", "upgrade", "remove", "search", "info", "installed"):
        print("pkg: expected install, upgrade, remove, search, info or installed", file=sys.stderr)
        return 2
    action, *operands = args
    if action == "search":
        return search(" ".join(operands))
    if action == "installed":
        result = run(["pacman", "-Qq"], capture=True, timeout=QUERY_TIMEOUT)
        if result.returncode == 0 and operands:
            result.stdout = "".join(name + "\n" for name in result.stdout.splitlines()
                                    if all(word.casefold() in name.casefold() for word in operands))
        return _print_result(result)
    manager = preferred_manager()
    if action == "info":
        if len(operands) != 1 or operands[0].startswith("-"):
            return 2
        name = operands[0]
        local = run(["pacman", "-Si", "--", name], capture=True, timeout=QUERY_TIMEOUT)
        if local.returncode == 0:
            return _print_result(local)
        installed = run(["pacman", "-Qi", "--", name], capture=True, timeout=QUERY_TIMEOUT)
        if installed.returncode == 0:
            return _print_result(installed)
        if manager == "pacman":
            return _print_result(local)
        argv = (["shelly", "search", "aur", "--detail", name] if manager == "shelly"
                else [manager, "-Si", "--", name])
        return _print_result(run(argv, capture=True, timeout=QUERY_TIMEOUT))
    if action in ("install", "remove") and (not operands or any(p.startswith("-") for p in operands)):
        return 2
    if action != "install":
        if action == "remove" and manager == "shelly":
            repo = run(["pacman", "-Slq"], capture=True, timeout=QUERY_TIMEOUT)
            if repo.returncode:
                return _print_result(repo)
            groups = _group_operands(operands, set(repo.stdout.splitlines()))
            if groups is None:
                return 2
            return _run_groups("remove", groups, manager)
        return run(command(action, operands, manager=manager)).returncode

    repo = run(["pacman", "-Slq"], capture=True, timeout=QUERY_TIMEOUT)
    if repo.returncode:
        return _print_result(repo)
    groups = _group_operands(operands, set(repo.stdout.splitlines()))
    if groups is None:
        return 2
    return _run_groups("install", groups, manager)
