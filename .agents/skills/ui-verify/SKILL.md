---
name: ui-verify
description: >-
  Run automated visual and runtime self-verification after modifying Nyxuri Shell
  QML UI (shell/) or Textual TUI (nyxuri/tui/). Use before handing UI changes
  back to the user for final visual review.
---

# UI Verify（视觉与运行态自审）

修改 `shell/` QML 或 `nyxuri/tui/` 后，先自审再交付人工过目。

## 步骤

1. **定向单测与 M3E 门禁**：
   - Shell：`python3 -m unittest tests/shell/ui/test_m3e_design_gates.py tests/shell/ui/test_type_scale.py`（或对应域测试）。
   - TUI：`python3 -m unittest discover -s tests/tui -q`（含 Textual Pilot 交互路径）。
2. **运行态探针**（仅 Shell Bar/组件改动）：
   - 跑 `shell/scripts/dev/probe-bar.sh`；若当前环境无 Wayland，显式注明跳过，不假装通过。
3. **离屏截图自审（Light + Dark 双模式）**：
   - 地基/原语改动跑 `python3 shell/scripts/dev/showcase/render_m3e_showcase.py --out /tmp/nyxuri-m3e-shots`；业务组件参考 `shell/scripts/dev/render_readme_shots.py`（`QT_QPA_PLATFORM=offscreen`）。
   - 用 `read_file` 直接看图，按 `m3-expressive` 的 `anti-patterns.md` 检查：对齐居中、文字裁切、浅深色对比度、光学圆角、状态层透明感与零锯齿。
4. **修净交付**：发现问题就地修复并重跑步骤 1–3；交付时注明验证命令、截图结论与仍需实机过目的项。
