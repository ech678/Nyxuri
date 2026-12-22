---
name: compound-garden
description: >-
  Consolidate lessons learned and prune documentation drift after completing a
  batch of PRs or a milestone. Use for periodic doc gardening, archiving fixed
  issues, and keeping ROADMAP and llms-wiki lean and accurate.
---

# Compound Garden（复利沉淀与除草）

把每次踩坑沉淀为持久记忆，及时删除已完成事项，保持活区面积有界。

## 步骤

1. **沉淀裁决与坑点**：将本轮确认的架构定案、拒绝方案或平台陷阱写回 `llms-wiki/delayed-decisions.md` 或对应域契约页。
2. **清理已修复问题**：删除 `llms-wiki/shell/known-issues.md` 中已修复的 `- [x]` 条目（历史查 Git / CHANGELOG），保持活区只留当下坏项。
3. **压缩路线图**：已完成项直接从 `ROADMAP.md` 删除（历史查 Git / CHANGELOG），核对 `## 进行中` ≤3 项。
4. **修正漂移**：顺手核对受影响契约页的目录数、命令与测试路径是否仍存在。
5. **门禁验收**：运行 `python3 -m unittest tests/test_ai_specs.py`，全绿收工。
