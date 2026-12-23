
# Nyxuri Shell

> Nyxuri 自研桌面 Shell，基于 Quickshell、QML 与 Qt 6 构建，采用 100% 纯 QML/JS 架构。
> 上游母体为 [StatIndet/quickshell](https://github.com/StatIndet/quickshell)（Clavis，commit `91cdecb`）。

> ⚠️ **实验性功能**：完全处于开发阶段，已知问题较多，外观尚未开发，暂不推荐日常使用。默认外壳仍为 Noctalia；当前清单见 [known-issues](../llms-wiki/shell/known-issues.md)。

---

## 核心导航与真值体系

- **开发契约与红线**：[AGENTS.md](AGENTS.md)
- **路线图与当前阶段**：[../ROADMAP.md](../ROADMAP.md)
- **已知问题与暂缓缺口**：[known-issues](../llms-wiki/shell/known-issues.md)
- **知识库索引**（全项目唯一）：[../llms-wiki/llms.txt](../llms-wiki/llms.txt)
  - 架构矩阵：[../llms-wiki/shell/architecture-matrix.md](../llms-wiki/shell/architecture-matrix.md)
  - 开发调试指南：[../llms-wiki/shell/development.md](../llms-wiki/shell/development.md)
  - 上游参考与重现：[../llms-wiki/shell/references.md](../llms-wiki/shell/references.md)

---

## 上游母体视觉基准 (Clavis Reference)


<table>
  <tr>
    <td width="25%"><a href="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2015-20-21.png"><img src="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2015-20-21.png" alt="Clavis Shell screenshot 1" width="100%" /></a></td>
    <td width="25%"><a href="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2015-23-30.png"><img src="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2015-23-30.png" alt="Clavis Shell screenshot 2" width="100%" /></a></td>
    <td width="25%"><a href="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2015-32-08.png"><img src="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2015-32-08.png" alt="Clavis Shell screenshot 3" width="100%" /></a></td>
    <td width="25%"><a href="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2015-33-40.png"><img src="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2015-33-40.png" alt="Clavis Shell screenshot 4" width="100%" /></a></td>
  </tr>
  <tr>
    <td width="25%"><a href="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2015-43-18.png"><img src="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2015-43-18.png" alt="Clavis Shell screenshot 5" width="100%" /></a></td>
    <td width="25%"><a href="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2021-42-49.png"><img src="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/Screenshot%20from%202026-09-12%2021-42-49.png" alt="Clavis Shell screenshot 6" width="100%" /></a></td>
    <td width="25%"><a href="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/recording_20260912_15-36-29_194021.gif"><img src="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/recording_20260912_15-36-29_194021.gif" alt="Clavis Shell animation 1" width="100%" /></a></td>
    <td width="25%"><a href="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/recording_20260912_22-20-48_544529.gif"><img src="https://raw.githubusercontent.com/StatIndet/picture/main/clavis-shell/recording_20260912_22-20-48_544529.gif" alt="Clavis Shell animation 2" width="100%" /></a></td>
  </tr>
</table>

## Acknowledgements

Nyxuri Shell builds on components and ideas from:

- [Clavis / StatIndet/quickshell](https://github.com/StatIndet/quickshell)
- [end4-pC](https://github.com/pctrade/end4-pC) & [Caelestia Shell](https://github.com/caelestia-dots/shell)
- [iNiR](https://github.com/snowarch/inir) & [Omarchy](https://github.com/basecamp/omarchy)
- [Noctalia](https://github.com/noctalia-dev/noctalia) & [dux-shell](https://github.com/duxlabs-dev/dux-shell)
- [QmlMaterial](https://github.com/hypengw/QmlMaterial) & [Zen Browser](https://github.com/zen-browser/desktop)
- [material-color-utilities](https://github.com/material-foundation/material-color-utilities), [rounded-polygon-ts](https://github.com/Knugel/rounded-polygon-ts), [SunCalc](https://github.com/mourner/suncalc), `smol-toml`, and [kdl-py](https://github.com/tabatkins/kdlpy)

# License

GPL-3.0-only (see [../LICENSE](../LICENSE)). Deduplicated third-party notices and verbatim texts live in [LICENSE](LICENSE).
