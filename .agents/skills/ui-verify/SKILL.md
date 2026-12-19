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

1. **定向单测**：
   - Shell：`python3 -m unittest discover -s tests/shell -q`（或对应域测试）。
   - TUI：`python3 -m unittest discover -s tests/tui -q`（含 Textual Pilot 交互路径）。
2. **运行态探针**（仅 Shell Bar/组件改动）：
   - 跑 `shell/scripts/dev/probe-bar.sh`；若当前环境无 Wayland，显式注明跳过，不假装通过。
3. **离屏截图自审**：
   - 参考 `shell/scripts/dev/render_readme_shots.py`（`QT_QPA_PLATFORM=offscreen`）渲染受影响组件 PNG 到临时目录。
   - 用 `read_file` 直接看图，逐项检查：对齐与居中、文字裁切/溢出、浅深色对比度、图标与圆角是否缺失。
4. **修净交付**：发现问题就地修复并重跑步骤 1–3；交付时注明验证命令、截图结论与仍需实机过目的项。
