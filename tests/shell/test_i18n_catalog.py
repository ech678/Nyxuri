#!/usr/bin/env python3
"""Shell i18n dictionary integrity gates.

Replaces the unwired dev/audit-i18n.py script with enforced contracts:

  1. No dead global keys — every top-level zh_CN.toml key must appear in the
     source corpus (QML/JS/PY/JSON/SH under shell/ plus engine/tests). Keys
     produced dynamically (card names, unit labels) live in catalog files the
     corpus already contains, so substring matching stays sound.
  2. No dead sections — a [Section] must either have a backing file in the
     tree or its name must be referenced somewhere (dynamic context use).
  3. Every literal I18n.tr/qsTr call resolves — the key exists globally or in
     the call's context section (Translations.js lookup order), so no ported
     component can ship English-only strings indefinitely.

Root cause history: 164 dead keys from sealed domains (cloud backup, weather
map, awww, lyrics) accumulated silently because nothing checked either
direction.
"""

from __future__ import annotations

import re
import tomllib
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SHELL_DIR = REPO_ROOT / "shell"
ZH_PATH = SHELL_DIR / "commons" / "i18n" / "zh_CN.toml"

_CORPUS_DIRS = (
    SHELL_DIR / "plugins",
    SHELL_DIR / "commons",
    SHELL_DIR / "ui",
    SHELL_DIR / "services",
    SHELL_DIR / "scripts",
    REPO_ROOT / "llms-wiki" / "archive" / "shell",
    REPO_ROOT / "tests",
    REPO_ROOT / "nyxuri",
)
_CORPUS_SUFFIXES = (".qml", ".js", ".py", ".json", ".sh", ".toml")

_CALL_RE = re.compile(
    r'(?:I18n|Trans)\.(?:tr|t)\(\s*"((?:[^"\\]|\\.)*)"(?:\s*,\s*"((?:[^"\\]|\\.)*)")?'
    r'|\bqsTr(?:late)?\(\s*"((?:[^"\\]|\\.)*)"(?:\s*,\s*"((?:[^"\\]|\\.)*)")?'
)
_KEY_RE = re.compile(r'^"((?:[^"\\]|\\.)*)"')

_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\", "'": "'"}


def _decode(raw: str) -> str:
    out, i = [], 0
    while i < len(raw):
        ch = raw[i]
        if ch == "\\" and i + 1 < len(raw):
            out.append(_ESCAPES.get(raw[i + 1], raw[i + 1]))
            i += 2
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def _corpus() -> str:
    chunks = []
    if (SHELL_DIR / "shell.qml").exists():
        chunks.append((SHELL_DIR / "shell.qml").read_text(encoding="utf-8", errors="replace"))
    for directory in _CORPUS_DIRS:
        if not directory.exists():
            continue
        for suffix in _CORPUS_SUFFIXES:
            for path in directory.rglob(f"*{suffix}"):
                if "__pycache__" in path.parts or "references" in path.parts:
                    continue
                # Vendored upstream baselines (B0) are inert: their literal
                # I18n.tr keys are not ours to catalog, and their text is not
                # a live consumer of our keys. Gates resume on promotion (B5).
                if "vendor" in path.parts:
                    continue
                # The dictionaries themselves are not corpus: a key matching
                # itself would void the dead-key contract. (manifest.toml IS
                # corpus — labels/titles are i18n keys living in manifests.)
                if path.parent == SHELL_DIR / "commons" / "i18n" or (
                    path.parent.name == "i18n" and path.parent.parent.parent == SHELL_DIR / "plugins"
                ):
                    continue
                chunks.append(path.read_text(encoding="utf-8", errors="replace"))
    return "\n".join(chunks)


def _type_stems() -> set:
    stems = set()
    for dir_path in [SHELL_DIR / sub for sub in ("commons", "ui", "services", "plugins")] + [REPO_ROOT / "llms-wiki" / "archive" / "shell"]:
        if not dir_path.exists():
            continue
        for suffix in (".qml", ".js"):
            for path in dir_path.rglob(f"*{suffix}"):
                if "__pycache__" not in path.parts:
                    stems.add(path.stem)
    return stems


class I18nCatalogIntegrity(unittest.TestCase):

    @classmethod
    def setUpClass(cls):
        with open(ZH_PATH, "rb") as f:
            cls.data = tomllib.load(f)
        # Runtime I18nService merges plugin-owned i18n/zh_CN.toml after base.
        for plugin_zh in sorted((SHELL_DIR / "plugins").glob("*/i18n/zh_CN.toml")):
            with open(plugin_zh, "rb") as f:
                extra = tomllib.load(f)
            for key, val in extra.items():
                if isinstance(val, dict) and isinstance(cls.data.get(key), dict):
                    cls.data[key].update(val)
                else:
                    cls.data[key] = val
        cls.globals = {k: v for k, v in cls.data.items() if not isinstance(v, dict)}
        cls.sections = {k: v for k, v in cls.data.items() if isinstance(v, dict)}
        cls.corpus = _corpus()
        cls.stems = _type_stems()

    def test_no_dead_global_keys(self):
        # Match BOTH the decoded key and its escaped literal form: a QML call
        # site carries "a\nb" as backslash-n, so searching only the decoded
        # text once misjudged 18 live keys as dead and purged them.
        def alive(key: str) -> bool:
            if key in self.corpus:
                return True
            escaped = key.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "\\t")
            return escaped in self.corpus

        dead = sorted(k for k in self.globals if not alive(k))
        self.assertEqual(dead, [], "zh_CN.toml global keys with zero consumers (sealed-domain residue)")

    def test_no_dead_sections(self):
        dead = []
        for name in sorted(self.sections):
            has_file = name in self.stems
            referenced = re.search(r"\b" + re.escape(name) + r"\b", self.corpus) is not None
            if not has_file and not referenced:
                dead.append(name)
        self.assertEqual(dead, [], "zh_CN.toml sections whose component is gone and name is unreferenced")

    def test_literal_calls_resolve(self):
        missing = []
        for match in _CALL_RE.finditer(self.corpus):
            key_raw = match.group(1) or match.group(3)
            ctx_raw = match.group(2) or match.group(4)
            key = _decode(key_raw)
            if not key:
                continue
            ctx = _decode(ctx_raw) if ctx_raw else ""
            in_ctx = ctx in self.sections and key in self.sections[ctx]
            if not in_ctx and key not in self.globals:
                missing.append(f"{key!r}" + (f" (ctx {ctx!r})" if ctx else ""))
        self.assertEqual(missing, [], "Literal I18n.tr/qsTr keys with no dictionary entry "
                                      "(component would render English forever)")


if __name__ == "__main__":
    unittest.main()
