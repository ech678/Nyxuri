#!/usr/bin/env python3
"""Offscreen-render the Material 3 Expressive showcases.

Builds a minimal synthetic Qt import tree pointing at the real shell/commons,
shell/ui, shell/ui/m3, shell/ui/preferences, and shell/ui/legacy directories
(zero Quickshell runtime required), then captures both Dark and Light PNGs using
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qml.
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
import tempfile
from pathlib import Path

SHELL = Path(__file__).resolve().parents[3]
QML_RUNNER = Path("/usr/lib/qt6/bin/qml")
SHOWCASE_QML = SHELL / "scripts" / "dev" / "showcase" / "m3e_showcase.qml"
CONTROLS_SHOWCASE_QML = SHELL / "scripts" / "dev" / "showcase" / "m3e_controls_showcase.qml"
MOTION_SHOWCASE_QML = SHELL / "scripts" / "dev" / "showcase" / "m3e_motion_showcase.qml"
SETTINGS_SHOWCASE_QML = SHELL / "scripts" / "dev" / "showcase" / "m3e_settings_showcase.qml"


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
    m3_dir = ui_dir / "m3"
    prefs_dir = ui_dir / "preferences"
    for d in (commons_dir, m3_dir, prefs_dir):
        d.mkdir(parents=True)

    # Minimal Quickshell stub so Appearance.qml loads under plain Qt6 qml.
    quickshell_dir = root / "Quickshell"
    quickshell_dir.mkdir(parents=True)
    (quickshell_dir / "Singleton.qml").write_text("import QtQuick\nQtObject {}\n", encoding="utf-8")
    (quickshell_dir / "qmldir").write_text("module Quickshell\nSingleton 1.0 Singleton.qml\n", encoding="utf-8")

    commons_names = ("Appearance.qml", "Fonts.qml", "M3Tokens.qml", "M3Motion.qml")
    commons_files = []
    for name in commons_names:
        dst = commons_dir / name
        dst.symlink_to(SHELL / "commons" / name)
        commons_files.append(dst)
    _write_qmldir(commons_dir, "qs.commons", commons_files)

    # Synthetic I18n stub so Settings atoms/panes load without Quickshell services.
    i18n_dir = commons_dir / "i18n"
    i18n_dir.mkdir(parents=True)
    i18n_stub = i18n_dir / "I18n.qml"
    i18n_stub.write_text(
        "pragma Singleton\nimport QtQuick\nQtObject {\n    function tr(s, ctx) { return s; }\n}\n",
        encoding="utf-8",
    )
    _write_qmldir(i18n_dir, "qs.commons.i18n", [i18n_stub])

    ui_names = (
        "MaterialSymbol.qml",
        "MaterialShapeCanvas.qml",
        "StyledText.qml",
        "StyledScrollBar.qml",
        "StyledListView.qml",
        "StyledFlickable.qml",
        "WheelScrollController.qml",
        "SplitMenuButton.qml",
    )
    ui_files = []
    for name in ui_names:
        src = SHELL / "ui" / name
        if src.is_file():
            dst = ui_dir / name
            dst.symlink_to(src)
            ui_files.append(dst)
    # Stub PopupToolTip (uses Quickshell Edges) & Settings nav/components for offscreen showcase.
    tooltip_stub = ui_dir / "PopupToolTip.qml"
    tooltip_stub.write_text(
        'import QtQuick\nItem { property string text: ""; property bool extraVisibleCondition: false }\n',
        encoding="utf-8",
    )
    ui_files.append(tooltip_stub)
    nav_dir = ui_dir / "nav"
    nav_dir.mkdir(exist_ok=True)
    for nav_name in ("NexusNavRow.qml", "NexusNavPane.qml", "NexusNavMath.js"):
        dst = nav_dir / nav_name
        dst.symlink_to(SHELL / "plugins" / "settings" / "nav" / nav_name)
    ui_comp_dir = ui_dir / "components"
    ui_comp_dir.mkdir(parents=True)
    for comp_name in ("NexusSearchBar.qml", "VerticalFadeFlickable.qml"):
        dst = ui_comp_dir / comp_name
        dst.symlink_to(SHELL / "plugins" / "settings" / "components" / comp_name)
    (ui_dir / "shapes").symlink_to(SHELL / "ui" / "shapes")
    effects_dir = ui_dir / "effects"
    effects_dir.mkdir(parents=True)
    effect_files = []
    for name in ("MaterialShapeCanvas.qml", "StyledRectangularShadow.qml"):
        src = SHELL / "ui" / "effects" / name
        if src.is_file():
            dst = effects_dir / name
            dst.symlink_to(src)
            effect_files.append(dst)
    _write_qmldir(effects_dir, "qs.ui.effects", effect_files)
    containers_dir = ui_dir / "containers"
    containers_dir.mkdir(parents=True)
    container_files = []
    for name in ("StyledFlickable.qml", "StyledListView.qml", "StyledScrollBar.qml", "WheelScrollController.qml"):
        src = SHELL / "ui" / "containers" / name
        if src.is_file():
            dst = containers_dir / name
            dst.symlink_to(src)
            container_files.append(dst)
    _write_qmldir(containers_dir, "qs.ui.containers", container_files)
    _write_qmldir(ui_dir, "qs.ui", ui_files)
    with (ui_dir / "qmldir").open("a", encoding="utf-8") as fh:
        fh.write("NexusNavRow 1.0 nav/NexusNavRow.qml\n")
        fh.write("NexusNavPane 1.0 nav/NexusNavPane.qml\n")

    m3_files = []
    for src in sorted((SHELL / "ui" / "m3").glob("*.qml")):
        dst = m3_dir / src.name
        dst.symlink_to(src)
        m3_files.append(dst)
    _write_qmldir(m3_dir, "qs.ui.m3", m3_files)

    prefs_files = []
    for src in sorted((SHELL / "ui" / "preferences").glob("*.qml")):
        dst = prefs_dir / src.name
        dst.symlink_to(src)
        prefs_files.append(dst)
    _write_qmldir(prefs_dir, "qs.ui.preferences", prefs_files)


def _render_mode(
    import_root: Path,
    qml_path: Path,
    proxy_name: str,
    width: int,
    height: int,
    mode: str,
    out_path: Path,
) -> tuple[int, str]:
    harness = import_root / f"run_{proxy_name}_{mode}.qml"
    proxy = import_root / f"{proxy_name}.qml"
    if not proxy.exists():
        proxy.symlink_to(qml_path)
    harness.write_text(
        f"""import QtQuick
import QtQuick.Window

Window {{
    id: win
    width: {width}
    height: {height}
    visible: true
    color: "transparent"

    {proxy_name} {{
        id: view
        anchors.fill: parent
        mode: "{mode}"
    }}

    Timer {{
        interval: 300
        running: true
        onTriggered: view.grabToImage(function(result) {{}})
    }}

    Timer {{
        interval: 650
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
    parser = argparse.ArgumentParser(description="Render M3E showcase PNGs offscreen")
    parser.add_argument("--out", default="/tmp/nyxuri-m3e-shots", help="Output directory")
    parser.add_argument(
        "--suite",
        choices=("foundation", "controls", "motion", "settings", "all"),
        default="all",
        help="Which showcase suite to render",
    )
    args = parser.parse_args(argv)

    if not QML_RUNNER.is_file():
        print(f"SKIP: Qt6 qml runner not found at {QML_RUNNER}", file=sys.stderr)
        return 1

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    suites = []
    if args.suite in ("foundation", "all"):
        suites.append(("m3e-showcase", SHOWCASE_QML, "M3EShowcaseProxy", 1120, 760))
    if args.suite in ("controls", "all"):
        suites.append(("m3e-controls", CONTROLS_SHOWCASE_QML, "M3EControlsShowcaseProxy", 1440, 960))
    if args.suite in ("motion", "all"):
        suites.append(("m3e-motion", MOTION_SHOWCASE_QML, "M3EMotionShowcaseProxy", 1440, 900))
    if args.suite in ("settings", "all"):
        suites.append(("m3e-settings", SETTINGS_SHOWCASE_QML, "M3ESettingsShowcaseProxy", 1280, 920))

    with tempfile.TemporaryDirectory(prefix="nyxuri-m3e-") as tmp:
        import_root = Path(tmp)
        _build_import_tree(import_root)
        failed = False
        for prefix, qml_path, proxy_name, width, height in suites:
            for mode in ("dark", "light"):
                out_png = out_dir / f"{prefix}-{mode}.png"
                if out_png.exists():
                    out_png.unlink()
                code, output = _render_mode(import_root, qml_path, proxy_name, width, height, mode, out_png)
                filtered = [
                    ln for ln in output.splitlines()
                    if ln.strip() and "Gtk-WARNING" not in ln and "Theme parsing error" not in ln
                ]
                if filtered:
                    print(f"[{prefix}/{mode}] diagnostics:")
                    for ln in filtered:
                        print(f"  {ln}")
                if code != 0 or not out_png.is_file():
                    print(f"FAIL [{prefix}/{mode}]: exit={code}, file_exists={out_png.is_file()}", file=sys.stderr)
                    failed = True
                else:
                    print(f"OK [{prefix}/{mode}]: {out_png} ({out_png.stat().st_size} bytes)")
        return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
