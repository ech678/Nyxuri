#!/usr/bin/env python3
"""Offscreen-render the Phase 1 Material 3 Expressive foundation showcase.

Builds a minimal synthetic Qt import tree pointing at the real shell/commons
and shell/ui directories (zero Quickshell runtime required), then captures
both Dark and Light PNGs using QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml.
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

SHELL = Path(__file__).resolve().parents[2]
QML_RUNNER = Path("/usr/lib/qt6/bin/qml")
SHOWCASE_QML = SHELL / "scripts" / "dev" / "m3e_showcase.qml"


def _write_qmldir(directory: Path, module_name: str, files: list[Path]) -> None:
    lines = [f"module {module_name}"]
    for path in sorted(files):
        first = path.read_text(encoding="utf-8", errors="ignore").splitlines()[:3]
        is_singleton = any(ln.strip() == "pragma Singleton" for ln in first)
        prefix = "singleton " if is_singleton else ""
        lines.append(f"{prefix}{path.stem} 1.0 {path.name}")
    (directory / "qmldir").write_text("\n".join(lines) + "\n", encoding="utf-8")


def _build_import_tree(root: Path) -> None:
    qs_dir = root / "qs"
    commons_dir = qs_dir / "commons"
    ui_dir = qs_dir / "ui"
    commons_dir.mkdir(parents=True)
    ui_dir.mkdir(parents=True)

    # Minimal Quickshell stub so Appearance.qml loads under plain Qt6 qml.
    quickshell_dir = root / "Quickshell"
    quickshell_dir.mkdir(parents=True)
    (quickshell_dir / "Singleton.qml").write_text("import QtQuick\nQtObject {}\n", encoding="utf-8")
    (quickshell_dir / "qmldir").write_text("module Quickshell\nSingleton 1.0 Singleton.qml\n", encoding="utf-8")

    commons_names = ("Appearance.qml", "Animations.qml", "Fonts.qml", "M3Tokens.qml", "M3Motion.qml")
    commons_files = []
    for name in commons_names:
        src = SHELL / "commons" / name
        dst = commons_dir / name
        dst.symlink_to(src)
        commons_files.append(dst)
    _write_qmldir(commons_dir, "qs.commons", commons_files)

    ui_names = ("M3SpatialAnim.qml", "M3EffectsAnim.qml", "M3ColorAnim.qml", "M3Surface.qml", "M3StateLayer.qml")
    ui_files = []
    for name in ui_names:
        src = SHELL / "ui" / name
        dst = ui_dir / name
        dst.symlink_to(src)
        ui_files.append(dst)
    _write_qmldir(ui_dir, "qs.ui", ui_files)


def _render_mode(import_root: Path, mode: str, out_path: Path) -> tuple[int, str]:
    harness = import_root / f"run_{mode}.qml"
    harness.write_text(
        f"""import QtQuick
import QtQuick.Window
import "file://{SHOWCASE_QML.parent.as_posix()}" as Showcase

Window {{
    id: win
    width: 1120
    height: 760
    visible: true
    color: "transparent"

    Showcase.M3EShowcaseProxy {{
        id: view
        anchors.fill: parent
    }}

    Component.onCompleted: {{
        view.mode = "{mode}";
    }}

    Timer {{
        interval: 350
        running: true
        onTriggered: view.grabToImage(function(result) {{}})
    }}

    Timer {{
        interval: 700
        running: true
        onTriggered: view.grabToImage(function(result) {{
            result.saveToFile("{out_path.as_posix()}");
            Qt.exit(0);
        }})
    }}
}}
""",
        encoding="utf-8",
    )
    # Use a symlink named M3EShowcaseProxy.qml inside import_root so plain QML imports it cleanly.
    proxy = import_root / "M3EShowcaseProxy.qml"
    if not proxy.exists():
        proxy.symlink_to(SHOWCASE_QML)
    # Re-render harness importing from local directory.
    harness.write_text(
        f"""import QtQuick
import QtQuick.Window

Window {{
    id: win
    width: 1120
    height: 760
    visible: true
    color: "transparent"

    M3EShowcaseProxy {{
        id: view
        anchors.fill: parent
        mode: "{mode}"
    }}

    Timer {{
        interval: 250
        running: true
        onTriggered: view.grabToImage(function(result) {{}})
    }}

    Timer {{
        interval: 550
        running: true
        onTriggered: view.grabToImage(function(result) {{
            const ok = result.saveToFile("{out_path.as_posix()}");
            if (!ok) {{
                console.error("Failed to save showcase PNG: {out_path.as_posix()}");
                Qt.exit(2);
            }}
            Qt.exit(0);
        }})
    }}
}}
""",
        encoding="utf-8",
    )

    env = os.environ.copy()
    env["QT_QPA_PLATFORM"] = "offscreen"
    env["QML_IMPORT_PATH"] = str(import_root)
    env["QT_QUICK_CONTROLS_STYLE"] = "Basic"

    proc = subprocess.run(
        [str(QML_RUNNER), "-I", str(import_root), str(harness)],
        env=env,
        capture_output=True,
        text=True,
        timeout=25,
        check=False,
    )
    output = (proc.stdout + "\n" + proc.stderr).strip()
    return proc.returncode, output


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Render M3E Phase 1 showcase PNGs offscreen")
    parser.add_argument("--out", default="/tmp/nyxuri-m3e-shots", help="Output directory")
    args = parser.parse_args(argv)

    if not QML_RUNNER.is_file():
        print(f"SKIP: Qt6 qml runner not found at {QML_RUNNER}", file=sys.stderr)
        return 1

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="nyxuri-m3e-") as tmp:
        import_root = Path(tmp)
        _build_import_tree(import_root)
        failed = False
        for mode in ("dark", "light"):
            out_png = out_dir / f"m3e-showcase-{mode}.png"
            if out_png.exists():
                out_png.unlink()
            code, output = _render_mode(import_root, mode, out_png)
            # Filter noisy host GTK CSS warnings unrelated to QML.
            filtered = [
                ln for ln in output.splitlines()
                if ln.strip() and "Gtk-WARNING" not in ln and "Theme parsing error" not in ln
            ]
            if filtered:
                print(f"[{mode}] diagnostics:")
                for ln in filtered:
                    print(f"  {ln}")
            if code != 0 or not out_png.is_file():
                print(f"FAIL [{mode}]: exit={code}, file_exists={out_png.is_file()}", file=sys.stderr)
                failed = True
            else:
                print(f"OK [{mode}]: {out_png} ({out_png.stat().st_size} bytes)")
        return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
