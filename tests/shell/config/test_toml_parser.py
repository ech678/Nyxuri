"""TOML 1.0 boundary and roundtrip contract tests for shell/commons/Toml.js."""

from __future__ import annotations

import json
import subprocess
import unittest

from tests.utils import REPO_ROOT

TOML_JS = REPO_ROOT / "shell" / "commons" / "Toml.js"


def _eval_toml(script: str) -> dict:
    harness = (
        'const fs = require("fs");\n'
        f'const src = fs.readFileSync({json.dumps(str(TOML_JS))}, "utf8")\n'
        '  .split("\\n").filter(l => l.trim() !== ".pragma library").join("\\n");\n'
        'const Toml = new Function(src + "\\nreturn { parse, stringify };")();\n'
        + script
    )
    proc = subprocess.run(
        ["node", "-e", harness],
        capture_output=True,
        text=True,
        check=False,
        timeout=15,
    )
    if proc.returncode != 0:
        raise AssertionError(f"node failed ({proc.returncode}): {proc.stderr or proc.stdout}")
    return json.loads(proc.stdout)


class TestTomlParser(unittest.TestCase):
    def test_strings_escapes_and_multiline(self):
        doc = r'''
basic = "line1\nline2\t\"quoted\" \\ \u0041 \U0001F600"
literal = 'C:\Users\ray\no\escape'
multi_basic = """
hello \
   world
"""
multi_lit = ''' + "'''\nraw \\n text\n'''"
        data = _eval_toml(f"console.log(JSON.stringify(Toml.parse({json.dumps(doc)})));")
        self.assertEqual(data["basic"], 'line1\nline2\t"quoted" \\ A 😀')
        self.assertEqual(data["literal"], r"C:\Users\ray\no\escape")
        self.assertEqual(data["multi_basic"], "hello world\n")
        self.assertEqual(data["multi_lit"], "raw \\n text\n")

    def test_keys_tables_arrays_and_inline_tables(self):
        doc = """
# Top-level comment
bare_key-1 = true
"quoted.key" = false
dotted.a.b = 42

[include]
files = [
  "binds.toml",
  "rules.toml", # trailing comment
]

[inline]
point = { x = 1, y = 2 }

[[products]]
name = "Hammer"
sku = 738_594_937

[[products]]
name = "Nail"
sku = 284758393
"""
        data = _eval_toml(f"console.log(JSON.stringify(Toml.parse({json.dumps(doc)})));")
        self.assertTrue(data["bare_key-1"])
        self.assertFalse(data["quoted.key"])
        self.assertEqual(data["dotted"]["a"]["b"], 42)
        self.assertEqual(data["include"]["files"], ["binds.toml", "rules.toml"])
        self.assertEqual(data["inline"]["point"], {"x": 1, "y": 2})
        self.assertEqual(len(data["products"]), 2)
        self.assertEqual(data["products"][0]["sku"], 738594937)
        self.assertEqual(data["products"][1]["name"], "Nail")

    def test_numbers_and_stringify_roundtrip(self):
        doc = """
hex = 0xdead_beef
oct = 0o755
bin = 0b1101
exp = 1e3
pos_inf = inf
neg_inf = -inf
not_num = nan
"""
        res = _eval_toml(
            f"const p = Toml.parse({json.dumps(doc)});\n"
            "console.log(JSON.stringify({"
            "hex: p.hex, oct: p.oct, bin: p.bin, exp: p.exp,"
            "posInf: p.pos_inf === Infinity, negInf: p.neg_inf === -Infinity,"
            "isNan: Number.isNaN(p.not_num)"
            "}));"
        )
        self.assertEqual(res["hex"], 0xDEADBEEF)
        self.assertEqual(res["oct"], 0o755)
        self.assertEqual(res["bin"], 0b1101)
        self.assertEqual(res["exp"], 1000)
        self.assertTrue(res["posInf"])
        self.assertTrue(res["negInf"])
        self.assertTrue(res["isNan"])

        rt = _eval_toml(
            'const orig = { title: "Nyxuri", nested: { count: 3, ok: true, items: ["a", "b"] } };\n'
            "const text = Toml.stringify(orig);\n"
            "console.log(JSON.stringify({ text, parsed: Toml.parse(text) }));"
        )
        self.assertEqual(rt["parsed"], {"title": "Nyxuri", "nested": {"count": 3, "ok": True, "items": ["a", "b"]}})

    def test_malformed_inputs_raise(self):
        bad_docs = [
            'a = "unterminated',
            "[unclosed",
            "a = 1\na = 2",
            "a = { x = 1",
            "[t]\nx = 1\n[t]\ny = 2",
        ]
        for bad in bad_docs:
            with self.subTest(bad=bad):
                res = _eval_toml(
                    f"let ok = false; try {{ Toml.parse({json.dumps(bad)}); }} catch (e) {{ ok = true; }}\n"
                    "console.log(JSON.stringify({ ok }));"
                )
                self.assertTrue(res["ok"])


if __name__ == "__main__":
    unittest.main()
