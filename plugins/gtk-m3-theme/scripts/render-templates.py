#!/usr/bin/env python3
"""Standalone M3 template renderer for Nyxuri GTK and Browser themes.

Evaluates {{ colors.<name>.<mode>.<format> }} strictly matching
Nyxuri's TemplateExpr.js specification and renders M3 CSS files.
"""

import argparse
import colorsys
import json
import os
import re
import subprocess
import sys
from pathlib import Path

COLOR_EXPR_RE = re.compile(r"\{\{\s*colors\.([a-zA-Z0-9_]+)\.([a-zA-Z0-9_]+)\.([a-zA-Z0-9_]+)\s*\}\}")


def get_active_mode() -> str:
    """Detect current system color scheme: 'dark' or 'light'."""
    try:
        res = subprocess.run(
            ["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"],
            capture_output=True,
            text=True,
            check=False,
            timeout=2,
        )
        if "prefer-light" in res.stdout:
            return "light"
    except Exception:
        pass
    return "dark"


def load_palette() -> tuple[dict[str, dict[str, str]], str]:
    """Load dual-mode token colors: { name: { 'dark': '#hex', 'light': '#hex' } }."""
    home = Path.home()
    palette_modes_file = home / ".local/state/quickshell/user/generated/nyxuri/palette-modes.json"
    active_mode = get_active_mode()

    if palette_modes_file.is_file():
        try:
            data = json.loads(palette_modes_file.read_text(encoding="utf-8"))
            dark = data.get("dark", {})
            light = data.get("light", {})
            tokens = {}
            for k in set(dark.keys()) | set(light.keys()):
                tokens[k] = {
                    "dark": dark.get(k, "#10131c"),
                    "light": light.get(k, "#faf9ff"),
                }
            return tokens, active_mode
        except Exception as exc:
            print(f"[!] Warning reading palette-modes.json: {exc}", file=sys.stderr)

    # Fallback to colors.json
    colors_file = home / ".local/state/quickshell/user/generated/nyxuri/colors.json"
    if colors_file.is_file():
        try:
            data = json.loads(colors_file.read_text(encoding="utf-8"))
            tokens = {k: {"dark": v, "light": v} for k, v in data.items()}
            return tokens, active_mode
        except Exception:
            pass

    # Built-in M3 fallback palette
    fallback = {
        "primary": {"dark": "#afc6ff", "light": "#0059c7"},
        "on_primary": {"dark": "#002d6c", "light": "#ffffff"},
        "primary_container": {"dark": "#004299", "light": "#d9e2ff"},
        "on_primary_container": {"dark": "#d9e2ff", "light": "#001943"},
        "secondary": {"dark": "#c2c3eb", "light": "#595c7e"},
        "on_secondary": {"dark": "#2b2e4d", "light": "#ffffff"},
        "secondary_container": {"dark": "#424465", "light": "#e0e0ff"},
        "on_secondary_container": {"dark": "#e0e0ff", "light": "#161937"},
        "surface": {"dark": "#10131c", "light": "#faf9ff"},
        "on_surface": {"dark": "#e0e2ef", "light": "#181b25"},
        "surface_variant": {"dark": "#434751", "light": "#e0e2ef"},
        "on_surface_variant": {"dark": "#c3c6d3", "light": "#434751"},
        "surface_container_lowest": {"dark": "#0a0e17", "light": "#ffffff"},
        "surface_container_low": {"dark": "#181b25", "light": "#f4f3fb"},
        "surface_container": {"dark": "#1c1f29", "light": "#eeeeef"},
        "surface_container_high": {"dark": "#262a34", "light": "#e8e7f1"},
        "surface_container_highest": {"dark": "#31353f", "light": "#e2e1ec"},
        "background": {"dark": "#10131c", "light": "#faf9ff"},
        "on_background": {"dark": "#e0e2ef", "light": "#181b25"},
        "outline": {"dark": "#8d909c", "light": "#747783"},
        "outline_variant": {"dark": "#434751", "light": "#c3c6d3"},
        "error": {"dark": "#ffb4ab", "light": "#ba1a1a"},
        "on_error": {"dark": "#690005", "light": "#ffffff"},
        "inverse_surface": {"dark": "#e0e2ef", "light": "#2d303a"},
        "inverse_on_surface": {"dark": "#2d303a", "light": "#eef0fd"},
    }
    return fallback, active_mode


def hex_to_rgb(hex_str: str) -> tuple[int, int, int]:
    hex_str = hex_str.lstrip("#")
    if len(hex_str) == 3:
        hex_str = "".join([c * 2 for c in hex_str])
    if len(hex_str) != 6:
        return 0, 0, 0
    return int(hex_str[0:2], 16), int(hex_str[2:4], 16), int(hex_str[4:6], 16)


def format_color(hex_str: str, fmt: str) -> str:
    r, g, b = hex_to_rgb(hex_str)
    if fmt == "hex":
        return hex_str.lower()
    if fmt == "hex_stripped":
        return hex_str.lstrip("#").lower()
    if fmt == "rgb":
        return f"rgb({r}, {g}, {b})"
    if fmt == "rgb_csv":
        return f"{r}, {g}, {b}"
    if fmt == "rgba":
        return f"rgba({r}, {g}, {b}, 1.0)"
    if fmt == "red":
        return str(r)
    if fmt == "green":
        return str(g)
    if fmt == "blue":
        return str(b)
    if fmt == "alpha":
        return "1.0"

    # HSL calculations matching TemplateExpr.js
    rf, gf, bf = r / 255.0, g / 255.0, b / 255.0
    h, l, s = colorsys.rgb_to_hls(rf, gf, bf)
    deg_h = round(h * 360)
    pct_s = round(s * 100)
    pct_l = round(l * 100)

    if fmt == "hsl":
        return f"hsl({deg_h}, {pct_s}%, {pct_l}%)"
    if fmt == "hsla":
        return f"hsla({deg_h}, {pct_s}%, {pct_l}%, 1.0)"
    if fmt == "hue":
        return str(deg_h)
    if fmt == "saturation":
        return str(pct_s)
    if fmt == "lightness":
        return str(pct_l)

    return hex_str


def render_content(content: str, tokens: dict[str, dict[str, str]], active_mode: str) -> str:
    def repl(m: re.Match) -> str:
        name, mode, fmt = m.group(1), m.group(2), m.group(3)
        res_mode = active_mode if mode == "default" else mode
        token = tokens.get(name)
        if not token:
            print(f"[!] Warning: missing token '{name}'", file=sys.stderr)
            return "#ff00ff"
        hex_val = token.get(res_mode, token.get("dark", "#10131c"))
        return format_color(hex_val, fmt)

    return COLOR_EXPR_RE.sub(repl, content)


def render_file(input_path: Path, output_path: Path, tokens: dict, active_mode: str) -> bool:
    try:
        if not input_path.is_file():
            print(f"[!] Input template not found: {input_path}", file=sys.stderr)
            return False
        content = input_path.read_text(encoding="utf-8")
        rendered = render_content(content, tokens, active_mode)
        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text(rendered, encoding="utf-8")
        print(f"[✓] Rendered: {input_path.name} -> {output_path}")
        return True
    except Exception as exc:
        print(f"[!] Error rendering {input_path}: {exc}", file=sys.stderr)
        return False


def main() -> int:
    parser = argparse.ArgumentParser(description="Render M3 templates")
    parser.add_argument("--template", help="Input template path")
    parser.add_argument("--output", help="Output path")
    parser.add_argument("--all", action="store_true", help="Render all standard targets")
    args = parser.parse_args()

    tokens, active_mode = load_palette()
    plugin_dir = Path(__file__).resolve().parent.parent
    templates_dir = plugin_dir / "templates"
    home = Path.home()

    if args.all or (not args.template and not args.output):
        success = True
        # 1. Render GTK 3.0 CSS
        success &= render_file(
            templates_dir / "gtk-3.0.css",
            home / ".config/gtk-3.0/gtk.css",
            tokens,
            active_mode,
        )
        # 2. Render GTK 4.0 CSS
        success &= render_file(
            templates_dir / "gtk-4.0.css",
            home / ".config/gtk-4.0/gtk.css",
            tokens,
            active_mode,
        )
        # 3. Render Firefox M3 userChrome into nyxuri cache for profile sync
        nyxuri_cache = home / ".cache/nyxuri"
        nyxuri_cache.mkdir(parents=True, exist_ok=True)
        success &= render_file(
            templates_dir / "firefox-userChrome.css",
            nyxuri_cache / "firefox-userChrome.css",
            tokens,
            active_mode,
        )
        success &= render_file(
            templates_dir / "firefox-userContent.css",
            nyxuri_cache / "firefox-userContent.css",
            tokens,
            active_mode,
        )
        return 0 if success else 1

    if args.template and args.output:
        success = render_file(
            Path(args.template).expanduser(),
            Path(args.output).expanduser(),
            tokens,
            active_mode,
        )
        return 0 if success else 1

    parser.print_help()
    return 1


if __name__ == "__main__":
    sys.exit(main())
