# 全桌面统一设计契约 (United Desktop Design)

> 本页是 Nyxuri 跨越 Shell、合成器（Umbriel / Niri）、工具包（GTK / Qt）、终端与输入法的全桌面视觉与交互统一契约；Shell 内部 L1–L3 M3E 细则见 [shell/design-system](shell/design-system.md)，配置落盘权限边界见 [config-boundary](config-boundary.md)。

这里说的「设计系统」不是某一家框架（如单纯的 Material Design），而是**用户在整台桌面上感知到的一切视觉与动效集合**。一切规则遵循两条母律：**单一真相源（不让同一层认两个爹）** 与 **保留用户掌控权（真控制分层暴露，假/死开关一律删除）**。

---

## 1. 字体单一真相（Fontconfig 基准）

- **单源原则**：系统级 Fontconfig（`~/.config/fontconfig/fonts.conf`）是 `sans-serif` / `serif` / `monospace` 与渲染微调（次像素、轻微微调、低分屏字重补偿）的唯一真值源。
- **三角色标准栈**：
  - **UI 正文**：跟随系统 `sans-serif`（作者 27" 2K 109 PPI 基线：`Sarasa UI J` + Regular→Medium 字重补偿），Shell / GTK 3·4 / Fcitx5 / Umbriel 标签栏统一跟随，禁止各自硬编码分裂出 5 套 UI 字体。
  - **等宽 / 终端 / 数值**：`JetBrainsMono Nerd Font`（Kitty、Shell `mono`/`numeric`、Fontconfig `monospace` 对齐，避免 Kitty 用非 Nerd 版被迫回退）。
  - **Expressive 展示 / 灵动岛时钟**：`Google Sans Flex`（支持可变轴 `wght/wdth/opsz/ROND`）。
- **反例禁令**：禁止在 `~/.local/share/fonts/` 残留 `.bak` 或重复副本劫持 `fc-match`；禁止在 GTK `settings.ini` 与 `gsettings` 维护两套冲突字族。

---

## 2. 合成器 ↔ Shell 的 Blur 与动效分工

Wayland 沙箱禁止客户端读取背后其他窗口像素，因此桌面光学与运动严格分权：

| 职责 | 唯一所有者 | 契约细节与 Why |
| --- | --- | --- |
| **背景模糊像素** | 合成器（Umbriel / Niri） | 负责对底层活窗口或缓存壁纸运行 Dual-Kawase 金字塔模糊。Umbriel 有效模糊半径为 $2^{\text{passes}+1}\times\text{radius}$；当前 `passes=3, radius=4` 对应 **64 px**，配合轻微噪点（`noise = 0.001` 去 8-bit 断层）与适度提鲜（防发灰）。 |
| **模糊裁剪边界** | 按 Wayland 表面类型与合成器能力分流 | **浮窗（`xdg-toplevel`）** 始终画 `1.0` 纯 M3 实底，由合成器全局 `window_rule` 统一施加 `0.90/0.85` 与模糊。**Layer 面板（`nyxuri-shell-*`）** 统一由 `shellBackgroundOpacity`（默认 `0.82`）控制底色透明度，并搭配零 FBO 空心外阴影 `OuterShadowEffect`（卡片内部 `alpha = 0`，避免黑影堵死模糊与发灰）：**Umbriel** 保持 `client_requests = false`、`supportsBlurRegions = false`，由 `[[layer_rule]]`（`blur = true` + `blur_ignore_alpha = 0.4`）原生按圆角模糊 `0.40 <= alpha < 1.0` 的面板区域并自动避开软阴影（Shell 隐藏无效模糊开关并一键打开 `~/.config/umbriel/appearance.toml`）；**Niri**（`supportsBlurRegions = true`）通过 `ext-background-effect-v1` + `CompositorBlurRegion`（`1px` 内缩与圆角下取整）裁剪模糊区域。 |
| **缓存 vs 活体** | 按表面空间位置分流 | 贴壁纸表面（**Bar**）走 `optimized / xray = true`（共享半分辨率壁纸缓存，极省 GPU）；覆盖活窗口的浮层（**Sidebars / Spotlight / Clipboard / Notifications / Dock / Session**）走 `optimized / xray = false`（实时模糊背后活窗口，避免 X 光穿帮）。 |
| **表面材质与前景** | Nyxuri Shell（Qt 6 RHI） | Shell 浮窗（`ControlCenterWindow` / `FilePickerWindow` / `WallpaperColorPicker`）永远绘制 `1.0` 纯正 M3 动态色阶（不吃 `shellBackgroundOpacity`），交由合成器像普通窗口一样施加 `0.90` 聚焦 / `0.85` 失焦透明度、动画与模糊；Layer 面板默认以 `0.82` 透明 M3 色阶 + 空心外阴影 `OuterShadowEffect` 透出干净原生模糊（设为 `100%` 即纯实底），6 大面板各自保留独立不透明度覆写滑块。 |
| **宏观空间动效** | 合成器 | 独占窗口开合/移动/缩放/最小化、工作区滑动、Overview 缩放与聚焦透明度过渡。保留现有 Umbriel/Niri 克制弹簧手感。 |
| **微观面板动效** | Nyxuri Shell（`M3Motion`） | 独占 Layer-Shell 面板生长/收起（`M3RevealContainer`）、圆角形变与状态层涟漪。Umbriel 当前恢复 `[animation.layers] enabled = true`（保留 `a9191af9` 既有图层动效手感）。 |

- **防双重透明叠加**：终端（如 Kitty 自带 `background_opacity`）在合成器规则中设 `opacity = 1.0`，由终端自己控制背景透明并保持文字 100% 锐利，禁止与合成器全局 `0.90/0.85` 相乘导致字迹发虚。

---

## 3. 工具包、图标、光标与终端色板对齐

- **GTK 3 / GTK 4（`plugins/theme/gtk-{3,4}.0.css`）**：与 Shell M3E 对齐三条底线——① Tooltip 使用 `inverse_surface` / `inverse_on_surface` + `4px` 圆角（匹配 `PopupToolTip`）；② 输入框 `entry` 取消 `100px` 药丸圆角，回归 M3 `8–12px`；③ 交互过渡改用 `150ms cubic-bezier(0.2, 0, 0, 1)`，禁止发黏的 `0.25s ease-in`；`success_color` 与 Shell 统一。
- **明暗成对图标与光标真值**：`nyxuri/host/theme.py` 切明暗模式时同步切换成对图标主题（如 `WhiteSur-light` ↔ `WhiteSur-dark`，同时写 `gsettings` 与 `gtk-{3,4}.0/settings.ini`），杜绝浅色模式挂深色图标；光标全桌面统一单真值（`capitaine-cursors`，合成器 `input.toml`/`config.kdl` 与 `gsettings` 对齐）。
- **Qt 主题栈**：保持零额外依赖的 `QT_QPA_PLATFORMTHEME=gtk3`（跟随 GTK3 Material You 配色）；模板页中 `qt5ct`/`qt6ct` 明确标注仅在用户主动切换 Qt 平台主题时生效。
- **终端 / TUI / Starship / Fastfetch 强调色契约**：三者共用终端 ANSI `magenta` 作为随壁纸联动的主强调色（依赖 `ThemePalette.js` 的 `harmonized` 映射）；启用 `terminalColors = "standard"` 时需明示或保留强调色语义。
- **单一兜底色板**：静态默认配置（Shell / Niri / Umbriel / Kitty / Starship）收敛为一套中性 M3 种子色，清理历史残留的 Nord / 静态蓝紫配色。

---

## 4. 验收方式

- 静态门禁：`tests/shell/ui/test_layer_namespaces.py`、`tests/shell/ui/test_m3e_design_gates.py`、`tests/test_ai_specs.py`。
- 环境一致性：`nyxuri doctor` 设计一致性检查项（字体劫持、GTK/gsettings 字体分裂、明暗图标错配、光标双标）。
- 实机目测：暗色 + 浅色双模式下核对 Bar、Sidebars、Spotlight、Notifications、Kitty、GTK4 应用与 Fcitx5 候选框的模糊边缘、对比度与动效衔接。
