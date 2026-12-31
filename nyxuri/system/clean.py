#!/usr/bin/env python3
"""Nyxuri clean-cache v4.1 — 勾选要清理的项目，回车执行。

安全模型（不可妥协）：
  1. 所有本地删除必须过 fence 闸门：目标严格位于白名单根之内；
  2. 符号链接一律不碰，防止逃出围栏；
  3. 只清空目录内容，目录本身永远保留；
  4. 外部命令一律参数列表，绝不拼接 shell 字符串；
  5. 干跑 (-n) 与实删共用同一条代码路径，动作层静默而已。
"""

import os
import shutil
import signal
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Callable, Optional, Set

from nyxuri.system.env import CLI_CMD, Colors, PROJECT_NAME
from nyxuri.system.fs import remove_path
from nyxuri.system.i18n import text
from nyxuri.system.proc import run_cmd
from nyxuri.system.ask import CheckboxEntry, CheckboxList, ensure_sudo, interactive, owns_tty, pause
from nyxuri.system.width import display_width, pad_display, truncate_display

TASK_KEYS = ("cache", "nv", "flatpak-cache", "steam", "thumbnails", "npm", "cargo",
             "trash", "scc", "orphans", "journal", "coredump", "var-tmp",
             "flatpak", "drop-caches", "trim")
DEFAULT_OFF = ("trim", "nv")  # TRIM 慢且日常非必需，nv 重编译耗性能，默认不勾

@dataclass
class _CleanState:
    dry: bool = False
    only_keys: Optional[Set[str]] = None
    warn_count: int = 0
    act_warned: bool = False


HOME: Optional[Path] = None
_STATE = _CleanState()


def reset_state() -> None:
    _STATE.dry = False
    _STATE.only_keys = None
    _STATE.warn_count = 0
    _STATE.act_warned = False


def _home() -> Path:
    if HOME is not None:
        return HOME
    return Path.home()


def t(zh: str, en: str) -> str:
    """Bilingual pick — the shared i18n text(); kept as a readability shim."""
    return text(zh, en)


def _c(code: str, s: str) -> str:
    """ANSI wrap honoring tty; code maps to the shared Colors palette."""
    palette = {
        "1;32": Colors.BOLD_GREEN, "1;33": Colors.BOLD_YELLOW,
        "1;35": Colors.BOLD_PURPLE, "1;36": Colors.BOLD_CYAN,
        "33": Colors.YELLOW, "32": Colors.GREEN, "2": Colors.DIM,
    }
    color = palette.get(code)
    if not color or not sys.stdout.isatty():
        return s
    return f"{color}{s}{Colors.RESET}"


def warn(message: str) -> None:
    _STATE.warn_count += 1
    print(_c("33", "  ! ") + message, file=sys.stderr)


def _help_text() -> str:
    return f"""{PROJECT_NAME} — {t("缓存清理", "Cache sweeper")}

{t("用法", "Usage")}: {CLI_CMD} clean [-n] [--only <任务,...>] [-h]

  -n, --dry-run       {t("干跑：只展示计划，不删除、不提权", "dry run: plan only, no deletion, no elevation")}
  --only <a,b,...>    {t("非交互执行指定任务（免确认），all = 全部", "run only these tasks (no prompts); all = everything")}
  -h, --help          {t("显示本帮助", "show this help")}

{t("交互模式：↑/↓/j/k 移动，Space 勾选，a 全选，n 清空，Enter 执行，Esc/q 取消。",
   "Interactive: ↑/↓/j/k move, Space toggle, a all, n none, Enter run, Esc/q cancel.")}
{t("默认全选（TRIM 与 NVIDIA 着色器缓存除外）。", "All on by default (except TRIM and NVIDIA shader cache).")}

{t("任务 key：", "Task keys:")} {", ".join(TASK_KEYS)}

{t("所有删除目标被限制在缓存、回收站等白名单目录内，绝不会触碰 $HOME 本身。",
   "Deletions are fenced inside cache/trash directories; $HOME itself is never touched.")}"""


# ---------- 基础工具 ----------

def human(n: float | int) -> str:
    x = float(n)
    for plugin in ("B", "KiB", "MiB", "GiB", "TiB"):
        if x < 1024 or plugin == "TiB":
            return f"{int(x)} B" if plugin == "B" else f"{x:.1f} {plugin}"
        x /= 1024


def tilde(path: Path | str) -> str:
    try:
        rel = Path(path).relative_to(_home())
    except ValueError:
        return str(path)
    return "~" if not rel.parts else "~/" + str(rel)


def probe(cmd: list[str], timeout: int = 600) -> Any:
    """只读探测：即使干跑也照常执行（du / pacman -Qdtq / pacdiff -o）。"""
    try:
        return run_cmd(cmd, capture_output=True, text=True, timeout=timeout)
    except (subprocess.TimeoutExpired, OSError):
        return None


def act(cmd: list[str], sudo: bool = False, input_text: Optional[str] = None, quiet: bool = False) -> Any:
    """变更型动作的唯一出口：干跑只打印，绝不执行。"""
    full = (["sudo"] if sudo else []) + cmd
    if _STATE.dry:
        print(t("  [干跑] 将执行: ", "  [dry-run] would run: ") + " ".join(full))
        return None
    stream_to_stdout = not quiet and (not owns_tty() or sys.stdout is not sys.__stdout__)
    try:
        if stream_to_stdout:
            r = run_cmd(
                full,
                input=input_text,
                text=True,
                timeout=1800,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
            )
            if r.stdout:
                sys.stdout.write(r.stdout)
                sys.stdout.flush()
        else:
            r = run_cmd(full, input=input_text, text=True, timeout=1800, capture_output=quiet)
    except (subprocess.TimeoutExpired, OSError) as exc:
        _STATE.act_warned = True
        warn(" ".join(full) + f": {exc}")
        return None
    if r.returncode != 0:
        _STATE.act_warned = True
        if r.returncode < 0:
            desc = signal.Signals(-r.returncode).name
        else:
            desc = f"exit {r.returncode}"
        warn(" ".join(full) + f" → {desc}")
    return r


# ---------- 围栏闸门 ----------

def _resolve(p: Path | str) -> Optional[Path]:
    try:
        return p.resolve(strict=True)
    except OSError:
        return None


def _fenced(child: Path, root: Path) -> bool:
    if child.is_symlink() or root.is_symlink():
        return False
    c, r = _resolve(child), _resolve(root)
    if not c or not r:
        return False
    if c == r or r not in c.parents:
        return False
    home = _home()
    if c == home or c in home.parents:
        return False
    return True


def fence_clear(root: Path, exclude: Optional[Set[Any]] = None) -> None:
    """清空 root 的内容（目录本身保留）。本地删除的唯一原语。"""
    if root.is_symlink():
        warn(t(f"跳过符号链接 {tilde(root)}", f"skip symlinked {tilde(root)}"))
        return
    if not root.is_dir():
        return
    try:
        entries = list(os.scandir(root))
    except OSError as exc:
        warn(f"{tilde(root)}: {exc}")
        return
    if _STATE.dry:
        count = len([e for e in entries if not (exclude and (e.name in exclude or Path(e.path) in exclude))])
        print(t(f"  [干跑] 将清空 {tilde(root)}（{count} 项）",
                f"  [dry-run] would clear {tilde(root)} ({count} items)"))
        return
    for entry in entries:
        p = Path(entry.path)
        if exclude and (entry.name in exclude or p in exclude):
            continue
        if p.is_symlink():
            warn(t(f"跳过符号链接: {p}", f"skip symlink: {p}"))
            continue
        if not _fenced(p, root):
            warn(t(f"拒绝越界项: {p}", f"refuse out-of-fence item: {p}"))
            continue
        try:
            remove_path(p, ignore_errors=False)
        except OSError as exc:
            warn(f"{p}: {exc}")
    if not _STATE.dry and root == _home() / ".cache":
        try:
            (root / "nv").mkdir(parents=True, exist_ok=True)
        except OSError:
            pass


def flatpak_cache_roots() -> list[Path]:
    base = _home() / ".var" / "app"
    if base.is_symlink() or not base.is_dir():
        return []
    rb = _resolve(base)
    if rb is None:
        return []
    try:
        entries = list(os.scandir(base))
    except OSError:
        return []
    roots = []
    for e in entries:
        if e.is_symlink():
            continue
        cache = Path(e.path) / "cache"
        rc = _resolve(cache)
        if rc and cache.is_dir() and rb in rc.parents:
            roots.append(cache)
    return roots


# ---------- 计量 ----------

def du(path: Path) -> Optional[int]:
    if path.is_symlink() or not path.is_dir():
        return None
    r = probe(["du", "-sb", "--", str(path)])
    if not r or not r.stdout:
        return None
    try:
        return int(r.stdout.strip().splitlines()[-1].split()[0])
    except (ValueError, IndexError):
        return None


def measured_roots(flat_roots: list[Path]) -> list[Path]:
    home = _home()
    roots = [home / r for r in (
        ".cache", ".cache/nv", ".thumbnails", ".npm",
        ".cargo/registry/cache", ".cargo/registry/src", ".cargo/git/db",
        ".local/share/Trash",
        ".local/share/Steam/steamapps/shadercache",
        ".local/share/Steam/steamapps/htmlcache",
        ".var/app", ".local/share/flatpak",
    )]
    roots += flat_roots
    roots += [Path("/var/cache/pacman/pkg"), Path("/var/log/journal"),
              Path("/var/lib/systemd/coredump"), Path("/var/tmp")]
    return [p for p in roots if p.is_dir() and not p.is_symlink()]


# ---------- 任务构建 ----------

def _append_system_tasks(tasks: list[dict[str, Any]], sizes: dict[Path, Any], home: Path, add: Callable[..., None]) -> None:
    orphans: list[str] = []
    if shutil.which("pacman"):
        r = probe(["pacman", "-Qdtq"])
        if r and r.returncode == 0:
            orphans = r.stdout.split()

        def _scc() -> None:
            pkg_cache = Path("/var/cache/pacman/pkg")
            if pkg_cache.is_dir() and not pkg_cache.is_symlink() and not Path("/var/lib/pacman/db.lck").exists():
                act(["find", str(pkg_cache), "-mindepth", "1", "-maxdepth", "1", "-type", "d", "-name", "download-*", "-exec", "rm", "-rf", "--", "{}", "+"], sudo=True)
            act(["pacman", "-Scc"], sudo=True, input_text="y\ny\n")

        add("scc", t("清空 pacman 包缓存", "Wipe pacman package cache"), "/var/cache/pacman/pkg (-Scc)", sizes.get(Path("/var/cache/pacman/pkg")), True, _scc)
    if orphans:
        names = " ".join(orphans[:6]) + (" …" if len(orphans) > 6 else "")
        add("orphans", t(f"移除 {len(orphans)} 个孤立包", f"Remove {len(orphans)} orphan package(s)"), names, None, True, lambda o=orphans: act(["pacman", "-Rns", "--noconfirm", *o], sudo=True))
    if shutil.which("journalctl"):
        add("journal", t("日志压缩至 3 天 / 100M", "Vacuum journal to 3 days / 100M"), "/var/log/journal", sizes.get(Path("/var/log/journal")), True, lambda: act(["journalctl", "--vacuum-time=3d", "--vacuum-size=100M", "--rotate"], sudo=True))
    if Path("/var/lib/systemd/coredump").is_dir():
        add("coredump", t("清空崩溃转储", "Wipe core dumps"), "/var/lib/systemd/coredump", sizes.get(Path("/var/lib/systemd/coredump")), True, lambda: act(["find", "/var/lib/systemd/coredump", "-mindepth", "1", "-maxdepth", "1", "-exec", "rm", "-rf", "--", "{}", "+"], sudo=True))
    if Path("/var/tmp").is_dir():
        add("var-tmp", t("清理 /var/tmp 旧文件", "Clean /var/tmp files older than 7 days"), "/var/tmp (>7d)", sizes.get(Path("/var/tmp")), True, lambda: act(["find", "/var/tmp", "-mindepth", "1", "-maxdepth", "1", "-mtime", "+7", "-exec", "rm", "-rf", "--", "{}", "+"], sudo=True))
    if shutil.which("flatpak") and ((home / ".local/share/flatpak").is_dir() or Path("/var/lib/flatpak").is_dir()):
        def _flatpak() -> None:
            if (home / ".local/share/flatpak").is_dir():
                act(["flatpak", "uninstall", "--unused", "--delete-data", "-y", "--user"])
            if Path("/var/lib/flatpak").is_dir():
                act(["flatpak", "uninstall", "--unused", "--delete-data", "-y", "--system"])

        add("flatpak", t("移除未用 Flatpak 运行时与数据", "Remove unused Flatpak runtimes and data"), "flatpak --unused --delete-data", sizes.get(home / ".local/share/flatpak"), False, _flatpak)
    add("drop-caches", t("释放内存页缓存", "Drop memory page caches"), "/proc/sys/vm/drop_caches", None, True, lambda: (act(["sync"]), act(["tee", "/proc/sys/vm/drop_caches"], sudo=True, input_text="3\n", quiet=True)))
    if shutil.which("fstrim"):
        def _fstrim() -> None:
            if not _STATE.dry:
                print(t("  TRIM 正在逐盘归还空闲块，期间没有进度输出，属正常…", "  TRIM is walking your disks; silence means it is working..."))
            act(["fstrim", "-av"], sudo=True)

        add("trim", t("TRIM 回收 SSD 空间", "TRIM to reclaim SSD space"), "fstrim -av", None, True, _fstrim)


def build_tasks(sizes: dict[Path, Any], flat_roots: list[Path]) -> list[dict[str, Any]]:
    tasks: list[dict[str, Any]] = []
    home = _home()

    def add(key: str, label: str, target: str, size: Any, sudo: bool, fn: Callable[[], Any]) -> None:
        tasks.append({"key": key, "label": label, "target": target, "size": size, "sudo": sudo, "run": fn})

    groups = [
        ("cache", t("清空用户缓存", "Clear user cache"), "~/.cache", [home / ".cache"]),
        ("nv", t("清空 NVIDIA 着色器缓存", "Clear NVIDIA shader cache"), "~/.cache/nv", [home / ".cache/nv"]),
        ("flatpak-cache", t("清空 Flatpak 应用缓存", "Clear Flatpak app caches"), "~/.var/app/*/cache", flat_roots),
        ("steam", t("清空 Steam 着色器缓存", "Clear Steam shader caches"), "~/.local/share/Steam/steamapps", [home / ".local/share/Steam/steamapps/shadercache", home / ".local/share/Steam/steamapps/htmlcache"]),
        ("thumbnails", t("清空旧版缩略图", "Clear legacy thumbnails"), "~/.thumbnails", [home / ".thumbnails"]),
        ("npm", t("清空 npm 缓存", "Clear npm cache"), "~/.npm", [home / ".npm"]),
        ("cargo", t("清空 Cargo 缓存", "Clear Cargo caches"), "~/.cargo/{registry,git}", [home / ".cargo/registry/cache", home / ".cargo/registry/src", home / ".cargo/git/db"]),
        ("trash", t("清空回收站（不可恢复）", "Empty trash (unrecoverable)"), "~/.local/share/Trash", [home / ".local/share/Trash"]),
    ]
    for key, label, target, roots in groups:
        for r in roots:
            if r.is_symlink():
                warn(t(f"跳过符号链接 {tilde(r)}", f"skip symlinked {tilde(r)}"))
        live = [r for r in roots if not r.is_symlink() and r.is_dir()]
        if live:
            fn = (lambda lr=live: [fence_clear(r, exclude={"nv", CLI_CMD}) for r in lr]) if key == "cache" else (lambda lr=live: [fence_clear(r) for r in lr])
            add(key, label, target, sum(sizes.get(r) or 0 for r in live) or None, False, fn)
    _append_system_tasks(tasks, sizes, home, add)
    return tasks


# ---------- 呈现 ----------

def _print_title() -> None:
    print()
    print("  " + _c("1;35", f"{PROJECT_NAME} · Cache Cleaner"))
    print("  " + _c("2", t("把磁盘还给你。", "Giving your disk back.")))


def _print_plan(tasks: list[dict[str, Any]]) -> None:
    header = (t("清理项", "Task"), t("目标", "Target"), t("体积", "Size"))
    rows = [header] + [
        (x["label"], x["target"], human(x["size"]) if x["size"] else "—") for x in tasks
    ]
    w1 = max(display_width(r[0]) for r in rows)
    w2 = max(display_width(r[1]) for r in rows)
    print()
    for i, (a, b, c) in enumerate(rows):
        line = "  " + pad_display(a, w1 + 1) + pad_display(b, w2 + 1) + c
        print(_c("2", line) if i == 0 else line)
    print("  " + "─" * (w1 + w2 + 14))


def _pacnew_hint() -> None:
    if not shutil.which("pacdiff"):
        return
    r = probe(["pacdiff", "-o"])
    files = [l for l in (r.stdout or "").splitlines() if l.strip()] if r else []
    if files:
        print()
        print(_c("33", t("  以下配置文件有 .pacnew/.pacsave 冲突，需手动合并：",
                        "  Config conflicts need manual merge:")))
        for f in files:
            print(f"    {f}")


def _big_folders() -> None:
    home = _home()
    r = probe(["du", "-x", "-b", "--max-depth=1", "--", str(home)], timeout=900)
    print()
    print("  " + _c("2", t("HOME 占用大户（≥100 MiB）：",
                          "Biggest folders under HOME (≥100 MiB):")))
    total = 0
    entries = []
    if r and r.stdout:
        home_s = str(home)
        for line in r.stdout.splitlines():
            parts = line.split("\t", 1)
            if len(parts) != 2:
                continue
            try:
                size = int(parts[0])
            except ValueError:
                continue
            if parts[1] == home_s:
                total = size
                continue
            entries.append((size, parts[1]))
    entries.sort(reverse=True)
    shown = [e for e in entries if e[0] >= 100 * 1024 * 1024][:8]
    if not shown:
        print("  " + t("（没有超过 100 MiB 的目录）", "(no folder over 100 MiB)"))
    for size, path in shown:
        print(f"  {human(size):>10}  {tilde(path)}")
    if total:
        print("  " + t(f"HOME 总计 {human(total)}", f"HOME total {human(total)}"))


# ---------- 勾选 UI（tui.CheckboxList 原语，KM3.5 接管） ----------

def _checkbox(tasks: list[dict[str, Any]]) -> Optional[list[str]]:
    """交互勾选。返回选中 key 列表；Esc/q 取消返回 None。"""
    if not interactive():
        return None  # no usable tty: never guess consent
    entries = [
        CheckboxEntry(
            key=x["key"],
            label=(
                f"{pad_display(truncate_display(x['label'], 29), 30)} "
                f"{pad_display(human(x['size']) if x['size'] else '—', 10)} "
                f"{x['target']}"
            ),
            checked=x["key"] not in DEFAULT_OFF,
        )
        for x in tasks
    ]
    chosen = CheckboxList("clean_menu_title", entries).run()
    return chosen


# ---------- 执行 ----------

def _elevate(sudo_tasks: list[dict[str, Any]]) -> bool:
    if _STATE.dry or not sudo_tasks:
        return True
    if not shutil.which("sudo"):
        warn(t("sudo 不可用，系统级任务将跳过", "sudo unavailable; system tasks skipped"))
        return False
    print()
    print(t("  提权以执行系统级清理…", "  Elevating for system cleanup..."))
    if not owns_tty():
        if ensure_sudo():
            return True
        warn(t("提权失败，系统级任务跳过", "elevation failed; system tasks skipped"))
        return False
    try:
        rc = run_cmd(["sudo", "-v"]).returncode
    except OSError as exc:
        warn(str(exc))
        return False
    if rc != 0:
        warn(t("提权失败，系统级任务跳过", "elevation failed; system tasks skipped"))
        return False
    return True


def _run_task(x: dict[str, Any]) -> None:
    _STATE.act_warned = False
    try:
        x["run"]()
    except Exception as exc:  # boundary: isolate individual cleanup task failures
        warn(f"{x['label']}: {exc}")
        _STATE.act_warned = True
    if _STATE.dry:
        return
    mark = _c("33", "!") if _STATE.act_warned else _c("32", "✓")
    print("  " + mark + " " + x["label"])


def _pause() -> None:
    pause(t("\n按回车退出…", "\nPress Enter to exit..."))


def _set_only(spec: str) -> None:
    keys: list[str] = []
    for part in spec.split(","):
        k = part.strip()
        if not k:
            continue
        if k == "all":
            _STATE.only_keys = set(TASK_KEYS)
            return
        if k not in TASK_KEYS:
            print(t(f"未知任务: {k}", f"unknown task: {k}"), file=sys.stderr)
            print(t("可选任务: ", "Valid tasks: ") + ", ".join(TASK_KEYS), file=sys.stderr)
            sys.exit(1)
        if k not in keys:
            keys.append(k)
    _STATE.only_keys = set(keys)


def _parse_args(argv: list[str]) -> None:
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("-h", "--help"):
            print(_help_text())
            sys.exit(0)
        if a in ("-n", "--dry-run"):
            _STATE.dry = True
        elif a == "--only":
            i += 1
            if i >= len(argv):
                print(t("--only 缺少参数", "--only requires a value"), file=sys.stderr)
                sys.exit(1)
            _set_only(argv[i])
        elif a.startswith("--only="):
            _set_only(a[len("--only="):])
        else:
            print(t(f"未知参数: {a}", f"unknown argument: {a}"), file=sys.stderr)
            print(_help_text(), file=sys.stderr)
            sys.exit(1)
        i += 1


def _select_clean_tasks(tasks: list[dict[str, Any]]) -> Optional[list[dict[str, Any]]]:
    if _STATE.only_keys is not None:
        chosen = [x for x in tasks if x["key"] in _STATE.only_keys]
        if not chosen:
            print(t("  没有匹配的任务。", "  No matching tasks."))
            return []
        _print_plan(chosen)
        return chosen
    if sys.stdin.isatty():
        keys = _checkbox(tasks)
        if keys is None:
            print(t("\n已取消，未做任何改动。", "\nCancelled. Nothing was changed."))
            return None
        chosen = [x for x in tasks if x["key"] in keys]
        if not chosen:
            print(t("  未选择任何项目，未做任何改动。", "  Nothing selected. Nothing was changed."))
        return chosen
    _print_plan(tasks)
    print()
    print(t("  非交互环境：用 --only <任务> 执行指定项，或 -n 只看计划。", "  Non-interactive: use --only <tasks> to run, or -n to preview."))
    return None


def main(argv: list[str]) -> int:
    try:
        _home()
    except (RuntimeError, OSError):
        print("cannot determine $HOME", file=sys.stderr)
        return 1
    reset_state()
    _parse_args(argv)
    if os.geteuid() == 0:
        print(t("请勿以 root 运行。", "Do not run as root."), file=sys.stderr)
        return 1
    _print_title()
    flat_roots = flatpak_cache_roots()
    measured = measured_roots(flat_roots)
    sizes = {p: du(p) for p in measured}
    before = sum(v or 0 for v in sizes.values())
    tasks = build_tasks(sizes, flat_roots)
    if not tasks:
        print(t("  没有可清理的项目。", "  Nothing to clean."))
        return 0
    _pacnew_hint()
    if _STATE.dry:
        _print_plan(tasks)
        for x in tasks:
            _run_task(x)
        _big_folders()
        print("\n  " + "─" * 44)
        print("  " + t("干跑模式：未删除任何文件，未提权。", "Dry-run: nothing deleted, no elevation."))
        _pause()
        return 0
    chosen = _select_clean_tasks(tasks)
    if chosen is None:
        return 1
    if not chosen:
        return 0
    print()
    for x in (t_item for t_item in chosen if not t_item["sudo"]):
        _run_task(x)
    sys_tasks = [x for x in chosen if x["sudo"]]
    if _elevate(sys_tasks):
        for x in sys_tasks:
            _run_task(x)
    else:
        for x in sys_tasks:
            print("  " + _c("2", "- " + x["label"]))
    _big_folders()
    print("\n  " + "─" * 44)
    freed = max(0, before - sum(du(p) or 0 for p in measured))
    print("  " + _c("1;32", t(f"共回收 {human(freed)}", f"Recovered {human(freed)}")))
    if _STATE.warn_count:
        print("  " + _c("33", t(f"（{_STATE.warn_count} 处警告，见上方）", f"({_STATE.warn_count} warning(s), see above)")))
    _pause()
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except KeyboardInterrupt:
        print("\n" + t("已中断。", "Interrupted."), file=sys.stderr)
        sys.exit(130)
