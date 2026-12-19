---
name: compound-garden
description: >-
  Consolidate lessons learned and prune documentation drift after completing a
  batch of PRs or a milestone. Use for periodic doc gardening, archiving fixed
  issues, and keeping ROADMAP and llms-wiki lean and accurate.
---

# Compound Garden（复利沉淀与除草）

把每次踩坑沉淀为持久记忆，把已完成历史冲进冻结归档，保持活区面积有界。

## 步骤

1. **沉淀裁决与坑点**：将本轮确认的架构定案、拒绝方案或平台陷阱写回 `llms-wiki/delayed-decisions.md` 或对应域契约页。
2. **冲刷已修复问题**：把 `llms-wiki/shell/known-issues.md` 中 `- [x]` 条目迁入 `llms-wiki/archive/shell-fixed-issues.md`，保持活区只留当下坏项。
3. **压缩路线图**：已完成项从 `ROADMAP.md` 删除或压缩为 1 行指针，明细追加至 `llms-wiki/archive/roadmap-history.md` 或 `shell-roadmap-ledger.md`；核对 `## 进行中` ≤3 项。
4. **修正漂移**：顺手核对受影响契约页的目录数、命令与测试路径是否仍存在。
5. **门禁验收**：运行 `python3 -m unittest tests/test_ai_specs.py`，全绿收工。
