#!/usr/bin/env python3
"""Read-only runtime performance snapshot & regression comparator for Nyxuri Shell.

Pure Python 3.11+ standard library. Observes an ALREADY-RUNNING Nyxuri Shell
instance via /proc/<pid>, read-only `qs-rs memory` / `qs-rs errors`, and
read-only `nyxuri-shell --ipc shell metrics` / `diagnostics`.

Hard rule (performance-plan.md §0): this script NEVER starts Quickshell,
qs-rs, Wayland, or any compositor window.
"""

from __future__ import annotations

import argparse
import datetime
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Any, Callable

REPO_ROOT = Path(__file__).resolve().parents[3]
SHELL_DIR = REPO_ROOT / "shell"
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))


def _parse_kb_field(text: str, field_name: str) -> int | None:
    match = re.search(rf"^{re.escape(field_name)}:\s+(\d+)\s+kB\b", text, re.MULTILINE)
    if not match:
        return None
    return int(match.group(1))


def parse_proc_status(text: str) -> dict[str, int | None]:
    """Parse relevant memory and thread counters from /proc/<pid>/status."""
    threads_match = re.search(r"^Threads:\s+(\d+)\b", text, re.MULTILINE)
    return {
        "rss_kb": _parse_kb_field(text, "VmRSS"),
        "vm_hwm_kb": _parse_kb_field(text, "VmHWM"),
        "rss_anon_kb": _parse_kb_field(text, "RssAnon"),
        "rss_file_kb": _parse_kb_field(text, "RssFile"),
        "rss_shmem_kb": _parse_kb_field(text, "RssShmem"),
        "threads": int(threads_match.group(1)) if threads_match else None,
    }


def parse_smaps_rollup(text: str) -> dict[str, int | None]:
    """Parse aggregate PSS counters from /proc/<pid>/smaps_rollup."""
    return {
        "pss_kb": _parse_kb_field(text, "Pss"),
        "pss_dirty_kb": _parse_kb_field(text, "Pss_Dirty"),
        "anon_huge_pages_kb": _parse_kb_field(text, "AnonHugePages"),
    }


def count_deleted_memfd(maps_text: str) -> int:
    """Count deleted memfd mappings (e.g. Qt V4 JSGCHeap / JITCode) in maps."""
    return sum(
        1
        for line in maps_text.splitlines()
        if "/memfd:" in line and "(deleted)" in line
    )


def parse_qs_rs_memory(text: str) -> dict[str, Any]:
    """Parse `qs-rs memory` output tolerantly while retaining the raw report."""
    lines = [ln.rstrip() for ln in text.splitlines() if ln.strip()]
    top_lines = lines[:40]
    metrics: dict[str, int | float | str] = {}
    for line in lines:
        m_mb = re.match(
            r"^\s*([A-Za-z][A-Za-z0-9 _/\-]{1,40}?)\s*[:=]\s*(\d+(?:\.\d+)?)\s*(KiB|MiB|GiB|KB|MB|GB|B)\b",
            line,
        )
        if m_mb:
            key = re.sub(r"[^a-z0-9]+", "_", m_mb.group(1).strip().lower()).strip("_")
            value = float(m_mb.group(2))
            unit = m_mb.group(3)
            scale = {
                "B": 1 / 1024,
                "KB": 1.0,
                "KiB": 1.0,
                "MB": 1024.0,
                "MiB": 1024.0,
                "GB": 1024.0 * 1024.0,
                "GiB": 1024.0 * 1024.0,
            }[unit]
            metrics.setdefault(f"{key}_kb", round(value * scale, 1))
    return {
        "available": bool(lines),
        "summary_metrics": metrics,
        "top_lines": top_lines,
        "raw": text.strip(),
    }


def parse_qs_rs_errors(text: str) -> dict[str, Any]:
    """Parse `qs-rs errors` output into categorized lines and total count."""
    lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
    if not lines:
        return {"available": True, "total_count": 0, "error_lines": [], "raw": ""}
    lower_joined = "\n".join(lines).lower()
    if len(lines) == 1 and ("no errors" in lower_joined or "0 errors" in lower_joined or "none" == lower_joined.strip(".")):
        return {"available": True, "total_count": 0, "error_lines": [], "raw": text.strip()}

    error_lines = [
        ln
        for ln in lines
        if not ln.startswith(("=", "-", "Instance ", "Config "))
        and not re.match(r"^(?:no|0)\s+(?:warnings?|errors?)\b", ln, re.IGNORECASE)
    ]
    total = 0
    for ln in error_lines:
        m_cnt = re.match(r"^(\d+)\s*[x×:]\s+", ln) or re.search(r"\((\d+)\s*(?:x|times|occurrences)?\)\s*$", ln, re.IGNORECASE)
        total += int(m_cnt.group(1)) if m_cnt else 1
    return {
        "available": True,
        "total_count": total,
        "error_lines": error_lines,
        "raw": text.strip(),
    }


def read_proc_snapshot(pid: int, proc_root: Path = Path("/proc")) -> dict[str, Any]:
    """Read memory, threads, fd count, and deleted memfd count for a PID."""
    base = proc_root / str(pid)
    if not base.is_dir():
        return {"available": False, "reason": f"{base} not found"}

    def _read_text(name: str) -> str | None:
        p = base / name
        try:
            return p.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            return None

    status_text = _read_text("status")
    rollup_text = _read_text("smaps_rollup")
    maps_text = _read_text("maps")

    fd_count: int | None
    try:
        fd_count = sum(1 for _ in (base / "fd").iterdir())
    except OSError:
        fd_count = None

    data: dict[str, Any] = {
        "available": status_text is not None,
        "fd_count": fd_count,
        "deleted_memfd_count": count_deleted_memfd(maps_text) if maps_text is not None else None,
    }
    if status_text is not None:
        data.update(parse_proc_status(status_text))
    if rollup_text is not None:
        data.update(parse_smaps_rollup(rollup_text))
    else:
        data.update({"pss_kb": None, "pss_dirty_kb": None, "anon_huge_pages_kb": None})
    return data


def _extract_tripped_count(metrics: dict[str, Any] | None) -> int | None:
    if not isinstance(metrics, dict):
        return None
    for key in ("tripped_units", "trippedUnits"):
        val = metrics.get(key)
        if isinstance(val, int):
            return val
        if isinstance(val, (list, dict)):
            return len(val)
    return None


def _extract_fatal_count(metrics: dict[str, Any] | None) -> int | None:
    if not isinstance(metrics, dict):
        return None
    val = metrics.get("fatal_log_count")
    return val if isinstance(val, int) else None


def compare_snapshots(
    baseline: dict[str, Any],
    current: dict[str, Any],
    *,
    max_pss_growth_pct: float = 10.0,
    max_deleted_memfd_delta: int = 10,
    allow_new_errors: bool = False,
) -> dict[str, Any]:
    """Compare current snapshot against baseline and flag budget regressions."""
    regressions: list[str] = []
    deltas: dict[str, Any] = {}

    b_proc = baseline.get("proc") if isinstance(baseline.get("proc"), dict) else {}
    c_proc = current.get("proc") if isinstance(current.get("proc"), dict) else {}

    for key in ("rss_kb", "pss_kb", "pss_dirty_kb", "rss_anon_kb", "vm_hwm_kb", "threads", "fd_count", "deleted_memfd_count"):
        bv = b_proc.get(key)
        cv = c_proc.get(key)
        if isinstance(bv, (int, float)) and isinstance(cv, (int, float)):
            diff = cv - bv
            pct = (diff / bv * 100.0) if bv > 0 else None
            deltas[key] = {"baseline": bv, "current": cv, "delta": diff, "pct": round(pct, 2) if pct is not None else None}
            if key == "pss_kb" and bv > 0 and pct is not None and pct > max_pss_growth_pct:
                regressions.append(f"PSS grew {pct:+.2f}% ({bv} -> {cv} kB, limit +{max_pss_growth_pct:.1f}%)")
            if key == "deleted_memfd_count" and diff > max_deleted_memfd_delta:
                regressions.append(f"deleted_memfd grew by {int(diff)} ({int(bv)} -> {int(cv)}, limit +{max_deleted_memfd_delta})")

    b_err = baseline.get("qs_rs_errors") if isinstance(baseline.get("qs_rs_errors"), dict) else {}
    c_err = current.get("qs_rs_errors") if isinstance(current.get("qs_rs_errors"), dict) else {}
    if isinstance(b_err.get("total_count"), int) and isinstance(c_err.get("total_count"), int):
        be, ce = b_err["total_count"], c_err["total_count"]
        deltas["qs_rs_errors"] = {"baseline": be, "current": ce, "delta": ce - be}
        if not allow_new_errors and ce > be:
            regressions.append(f"qs-rs errors increased ({be} -> {ce})")

    b_metrics = baseline.get("shell_metrics") if isinstance(baseline.get("shell_metrics"), dict) else None
    c_metrics = current.get("shell_metrics") if isinstance(current.get("shell_metrics"), dict) else None
    b_tripped, c_tripped = _extract_tripped_count(b_metrics), _extract_tripped_count(c_metrics)
    if b_tripped is not None and c_tripped is not None:
        deltas["tripped_units"] = {"baseline": b_tripped, "current": c_tripped, "delta": c_tripped - b_tripped}
        if c_tripped > b_tripped:
            regressions.append(f"tripped_units increased ({b_tripped} -> {c_tripped})")

    b_fatal, c_fatal = _extract_fatal_count(b_metrics), _extract_fatal_count(c_metrics)
    if b_fatal is not None and c_fatal is not None:
        deltas["fatal_log_count"] = {"baseline": b_fatal, "current": c_fatal, "delta": c_fatal - b_fatal}
        if c_fatal > b_fatal:
            regressions.append(f"fatal_log_count increased ({b_fatal} -> {c_fatal})")

    return {
        "passed": len(regressions) == 0,
        "regressions": regressions,
        "deltas": deltas,
    }


def _default_run(cmd: list[str], timeout: int = 15) -> subprocess.CompletedProcess[str]:
    return subprocess.run(cmd, cwd=REPO_ROOT, text=True, capture_output=True, timeout=timeout, check=False)


def _find_running_shell_pid() -> int | None:
    try:
        from nyxuri.host.shell_paths import probe_running_shells
        shells = probe_running_shells()
        for name, pid in shells:
            if name == "nyxuri-shell" and isinstance(pid, int):
                return pid
    except Exception:
        pass
    proc_root = Path("/proc")
    shell_bytes = str(SHELL_DIR).encode("utf-8")
    for entry in proc_root.iterdir():
        if not entry.name.isdigit():
            continue
        try:
            cmd = (entry / "cmdline").read_bytes()
        except OSError:
            continue
        if shell_bytes in cmd and b"ipc" not in cmd.split(b"\x00"):
            if b"qs" in cmd or b"quickshell" in cmd:
                return int(entry.name)
    return None


def collect_snapshot(
    *,
    pid: int | None = None,
    reclaim: bool = False,
    runner: Callable[..., subprocess.CompletedProcess[str]] = _default_run,
    proc_root: Path = Path("/proc"),
) -> dict[str, Any]:
    """Collect a read-only performance snapshot of an already-running shell."""
    from nyxuri.host.shell_paths import is_qs_rs_bin, resolve_qs_bin

    target_pid = pid if pid is not None else _find_running_shell_pid()
    if target_pid is None:
        raise RuntimeError("No running Nyxuri Shell instance found. Start your shell first or pass --pid.")

    qs_bin = resolve_qs_bin()
    is_rs = bool(qs_bin and is_qs_rs_bin(qs_bin))

    git_sha = runner(["git", "rev-parse", "HEAD"]).stdout.strip()
    git_dirty = bool(runner(["git", "status", "--porcelain"]).stdout.strip())

    runtime_version = None
    if qs_bin:
        ver_args = [qs_bin, "-v", "--version"] if is_rs else [qs_bin, "--version"]
        ver_proc = runner(ver_args)
        if ver_proc.returncode == 0 or ver_proc.stdout.strip():
            runtime_version = ver_proc.stdout.strip().splitlines()[0] if ver_proc.stdout.strip() else None

    proc_data = read_proc_snapshot(target_pid, proc_root=proc_root)

    qs_memory = None
    qs_memory_reclaim = None
    qs_errors = None
    if qs_bin and is_rs:
        mem_proc = runner([qs_bin, "memory", "--pid", str(target_pid)])
        if mem_proc.stdout.strip():
            qs_memory = parse_qs_rs_memory(mem_proc.stdout)
        err_proc = runner([qs_bin, "errors", "--pid", str(target_pid)])
        qs_errors = parse_qs_rs_errors(err_proc.stdout or err_proc.stderr)
        if reclaim:
            rec_proc = runner([qs_bin, "memory", "--pid", str(target_pid), "reclaim"])
            if rec_proc.stdout.strip():
                qs_memory_reclaim = parse_qs_rs_memory(rec_proc.stdout)

    shell_metrics = None
    launcher = SHELL_DIR / "nyxuri-shell"
    if launcher.is_file():
        m_proc = runner(["bash", str(launcher), "--ipc", "shell", "metrics"])
        if m_proc.returncode == 0 and m_proc.stdout.strip():
            try:
                shell_metrics = json.loads(m_proc.stdout)
            except json.JSONDecodeError:
                shell_metrics = {"raw": m_proc.stdout.strip()}

    return {
        "schema": 1,
        "timestamp_utc": datetime.datetime.now(datetime.UTC).isoformat(),
        "git_sha": git_sha,
        "git_dirty": git_dirty,
        "runtime_bin": qs_bin,
        "runtime_is_qs_rs": is_rs,
        "runtime_version": runtime_version,
        "pid": target_pid,
        "proc": proc_data,
        "qs_rs_memory": qs_memory,
        "qs_rs_memory_reclaim": qs_memory_reclaim,
        "qs_rs_errors": qs_errors,
        "shell_metrics": shell_metrics,
    }


def _fmt_mb(kb: Any) -> str:
    if not isinstance(kb, (int, float)):
        return "N/A"
    return f"{kb / 1024:.1f} MiB"


def format_summary(snapshot: dict[str, Any], comparison: dict[str, Any] | None = None) -> str:
    proc = snapshot.get("proc") or {}
    lines = [
        f"Nyxuri Shell Perf Snapshot (PID {snapshot.get('pid')})",
        f"  git     : {str(snapshot.get('git_sha') or 'unknown')[:12]}{' (dirty)' if snapshot.get('git_dirty') else ''}",
        f"  runtime : {snapshot.get('runtime_version') or snapshot.get('runtime_bin') or 'unknown'}",
        f"  memory  : RSS {_fmt_mb(proc.get('rss_kb'))} | PSS {_fmt_mb(proc.get('pss_kb'))} | "
        f"Pss_Dirty {_fmt_mb(proc.get('pss_dirty_kb'))} | Anon {_fmt_mb(proc.get('rss_anon_kb'))} | "
        f"HWM {_fmt_mb(proc.get('vm_hwm_kb'))}",
        f"  proc    : threads={proc.get('threads', 'N/A')} | fd={proc.get('fd_count', 'N/A')} | "
        f"deleted_memfd={proc.get('deleted_memfd_count', 'N/A')}",
    ]
    errs = snapshot.get("qs_rs_errors")
    if isinstance(errs, dict):
        lines.append(f"  errors  : qs-rs errors count={errs.get('total_count', 'N/A')}")
    if comparison is not None:
        status = "PASS" if comparison["passed"] else "FAIL"
        lines.append(f"\nComparison: {status}")
        for key, info in comparison.get("deltas", {}).items():
            pct = f" ({info['pct']:+.2f}%)" if info.get("pct") is not None else ""
            lines.append(f"  {key:20s}: {info['baseline']} -> {info['current']} (delta {info['delta']:+}){pct}")
        for reg in comparison.get("regressions", []):
            lines.append(f"  [REGRESSION] {reg}")
    return "\n".join(lines)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pid", type=int, help="Target running shell PID (default: auto-detect)")
    parser.add_argument("--reclaim", action="store_true", help="Also run `qs-rs memory reclaim` and capture post-reclaim state")
    parser.add_argument("--output", type=Path, help="Write JSON snapshot to path")
    parser.add_argument("--compare", type=Path, help="Compare against a baseline JSON snapshot")
    parser.add_argument("--max-pss-growth-pct", type=float, default=10.0)
    parser.add_argument("--max-deleted-memfd-delta", type=int, default=10)
    parser.add_argument("--allow-new-errors", action="store_true")
    parser.add_argument("--json", action="store_true", help="Print JSON payload to stdout")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        snapshot = collect_snapshot(pid=args.pid, reclaim=args.reclaim)
    except RuntimeError as exc:
        print(f"perf-snapshot: {exc}", file=sys.stderr)
        return 2

    comparison = None
    if args.compare is not None:
        if not args.compare.is_file():
            print(f"perf-snapshot: baseline not found: {args.compare}", file=sys.stderr)
            return 2
        baseline = json.loads(args.compare.read_text(encoding="utf-8"))
        comparison = compare_snapshots(
            baseline,
            snapshot,
            max_pss_growth_pct=args.max_pss_growth_pct,
            max_deleted_memfd_delta=args.max_deleted_memfd_delta,
            allow_new_errors=args.allow_new_errors,
        )

    if args.output is not None:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(snapshot, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    if args.json:
        payload = {"snapshot": snapshot} if comparison is not None else snapshot
        if comparison is not None:
            payload["comparison"] = comparison
        print(json.dumps(payload, ensure_ascii=False, indent=2))
    else:
        print(format_summary(snapshot, comparison))

    if comparison is not None and not comparison["passed"]:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
