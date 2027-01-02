# 设计契约与抄件宪章 (Design System)

> 本页是全 Shell 表面的设计契约与 M3 Expressive 演进台账：字号、圆角、间距、色彩角色、动效、交互反馈、
> 出生律，以及从参考树借件的方法论（抄件宪章）。
> **官方 Material 3 Expressive 精确规范与渐进式 Skill 真值**位于
> [.agents/skills/m3-expressive/SKILL.md](../../.agents/skills/m3-expressive/SKILL.md)
> （21 篇官方规范 + `anti-patterns.md` + 同步脚本）；
> **Phase 1 统一代码底座**为 `shell/commons/M3Tokens.qml` + `shell/commons/M3Motion.qml` +
> `shell/ui/{M3SpatialAnim,M3EffectsAnim,M3ColorAnim,M3Surface,M3StateLayer}.qml`。
> 数值棘轮门禁：`tests/shell/ui/test_m3e_design_gates.py`（已接入 `tests/check.py` Stop 钩子）。
> 历史基准与既有 D-1/D5 状态：字号一张表（D-1）与状态层合一均已落地（2026-11-21）
> （门禁 `tests/shell/ui/test_type_scale.py` 与 `tests/shell/ui/test_d1_design_unification.py`）；
> M3E 全局统一分期见本页末节「M3 Expressive 演进台账」。运行行为以源码为准，本页管「应该是什么」；
> 阶段与验收归 ROADMAP。

## 抄件宪章（怎么抄）

缝合感的来源不是「抄了多棵树」，而是**同一层认了两个爹**。正确抄法 = 分层认亲，
每层只有一个监护人；表面可以有不同母体，但必须共认更低的层。

### 分层认亲

| 层 | 内容 | 唯一母体 | 其它树的角色 |
| --- | --- | --- | --- |
| L1 设计宪法 | 字号/圆角/间距/色彩角色/动效数值 | **caelestia**（M3 官方数值） | 任何树的原件进库先换血成本页 token |
| L2 交互语言 | 状态层/ripple/hover 生长/形态 morph | **caelestia 语义**（hover 8%/press 10%）+ **end4 的 bar 密度语法**（26↔54 槽位展开） | iNiR/dux 只借参数（如 150ms 防误触） |
| L3 组件原子 | 按钮/滑杆/开关/行/卡/弹层/tooltip | **caelestia nexus 套件**为正典（T3 已入，6 域服役） | **同类禁止第二实现**；表面特有类（胶囊/槽位/岛面）除外 |
| L4 表面骨架 | 窗口/面板/布局壳 | 分表面认亲：bar = end4（Nyxuri 经典融合与岛基线）× noctalia-legacy-v4（解耦矩形底布/散装原子部件/NSectionEditor） · settings=caelestia · launcher=Spotlight 胶囊 + caelestia 列表（可选 Edge 贴底抽屉） · clipboard=iNiR 骨架 + caelestia 列表 + noctalia 预览 · 数据壳=iNiR | omarchy=宿主架构（已收口） |
| L5 数据服务 | niri 面/投影 | iNiR + 自研 | 用户不可见，与统一无关 |

### 抄件四问（任何新组件需求必走）

1. 这是哪一层的哪一类组件？
2. 正典库里已有同类原子吗？→ 有：直接用或扩展，**禁止再抄第二个同类**。
3. 没有 → 去该表面在 L4 认的母体树物理 `cp` 原件 → 剪裁依赖 → **换血** → 再做 Nyxuri 特有修改。
4. 母体树也没有 → 直接在本契约上自研（吃同一套 token 与交互语言长出来的组件自动是亲生的）。

### 换血纪律（Fork & Trim 四步）

物理 cp 原件 → 剪裁依赖 → **换血到 L1/L2**（重接 token 与交互语言，剥除母体私有
字号/颜色/圆角/间距/hover 语义）→ Nyxuri 特有修改。第三步是强制步骤，跳过即产生缝合。

### 冲突裁决顺序

宪法（L1/L2）> 表面母体（L4）> 组件原籍习惯。抄来的东西永远不携带母体私有值。

## Type Scale（全库一张表，D-1 定案，已落地）

唯一定义点 = `shell/commons/NexusStyle.qml`（D-1 时自 ui/ 迁入 Token 归宿 commons）；
`pixelSize` 直接收 dp 值（96dpi 下 dp=px）。Typography 单例与 `Appearance.font`
的 end4 字号阶梯已双双退役删除；全库字面 `pixelSize` 清零。

| 阶 | 档 | px | weight |
| --- | --- | --- | --- |
| Label | small | 11 | Regular (400) |
| Label | medium | 12 | Medium (500) |
| Label | large | 14 | Medium (500) |
| Body | small | 12 | Regular (400) |
| Body | medium | 14 | Regular (400) |
| Body | large | 16 | Regular (400) |
| Title | small | 14 | Medium (500) |
| Title | medium | 16 | Medium (500) |
| Title | large | 22 | Medium (500) |
| Headline | small | 24 | Medium (500) |
| Headline | medium | 28 | Medium (500) |
| Headline | large | 32 | Medium (500) |
| Display | small/medium/large | 36/45/57 | Regular（M3 规格档；caelestia 未消费，锁屏/时钟大数字用） |
| Mono | small/medium/large | 12/14/16 | Regular |
| Icon | small/medium/large/extraLarge | 20/24/32/48 | Material Symbols |

退役映射（2026-11-21 定案，按最近值原则、平值向下）：

- **Typography → NexusStyle**：同名恒等（M3 命名一致），文件删除。
- **end4 `Appearance.font.pixelSize` → NexusStyle**：`smallest 10→labelSmall 11 ·
  smaller 12→bodySmall · smallie 13→bodySmall · small 15→bodyMedium 14 ·
  normal 16→bodyLarge · large 17→bodyLarge · larger 19→icon.small 20（消费点全部是
  glyph 槽位 iconSize）· huge/title 22→titleLarge`；阶梯删除（family 字符串保留）。
- **字面值 → token**：文字按最近值（平值向下，如 13→12、15→14、18/19→16、20→22）；
  Material Symbols 家族的 glyph 文本走 icon 档；`Fonts.mono` 家族走 mono 档。
  bar 图标槽几何（19/17px iconSize）按 B-2/D-1 保留 end4 基线，不属字号。

正文主力 = `body.small`（UI 默认文字）；bar 密度表面以 Label 档起步。字族不内嵌、
跟随系统回退（红线：不为视觉引入内嵌字体或启动下载）；时钟/工作区数字字族保留
现有可配键。全局字号缩放轴（`fontScale` 乘算）保留为用户配置。

## 圆角（9 档 + 三个固定惯例）

`extraSmall 4 · small 8 · medium 12 · large 16 · largeIncreased 20 · extraLarge 28 ·
extraLargeIncreased 32 · extraExtraLarge 48 · full(=圆形)`。

固定惯例：**面板/弹层/大卡片 = extraLarge(28)**；**按钮圆角 morph：default=large(16)、
checked=medium(12)、pressed=small(8)**；**圆形元素（头像/开关/滑块手柄/搜索条）= full**。
列表容器 ConnectedRect：首尾 extraLarge(28)、中间 extraSmall(4)。bar 胶囊在经典兼容态默认 `fullRadius=height/2`，在解耦/自由定制模式下由 `0..32px` 全局或逐控件圆角自由裁定，不强制固定为半高圆形。

### 圆角裁剪与嵌套契约（2026-12-23 全仓审计定案）

QML 的 `clip: true` 只按外接矩形裁剪，不会随 `Rectangle.radius` 变圆；把 `radius + clip` 当圆角裁切会得到“外圆内方/月牙细边”。统一规则：

1. **能内缩就不裁剪**：内容四边留 `padding`，子半径用 `M3Tokens.innerRadius(outer, padding)` 保持同心（列表首尾行、表单、弹窗/菜单内容）。
2. **必须裁剪时用圆角 mask**：滚动视口、满幅图片、整卡内容用 `OpacityMask`/`MultiEffect`（`layer.enabled + layer.effect`）；mask 半径匹配被裁子卡自身圆角（Weather 26、QuickSliders 20、NotificationGroup 16、Spotlight rows/tiles 16、Clipboard cards 20、SplitMenuButton options 12），1px 描边留在 mask 外，`antialiasing: true`；只加在视口/整卡/图片上，不对每个 delegate 加离屏层。
3. **滚动视口**：`SidebarFlickable.maskCornerRadius/maskTopCorners/maskBottomCorners`、`NexusPageBase.maskCornerRadius` 为复用入口；header 在 flick 外时可同时裁上下，header 在 flick 内时只裁底部。内容末尾留 ≥ mask 半径的 spacer/footer，保证末项可完整滚入圆角（Weather、QS、Clipboard、Spotlight、FilePicker、NotificationList、BarLiveEditor 已按此处理）。**横向溢出行**（`ClipboardCategoryBar` chips、`NotificationContent` 动作行）复用 `ui/HorizontalFadeFlickable`：仅 `contentWidth > width` 时按 `fadeWidth` 做左右渐隐并加等宽首尾安全 padding；`revealItem()` 在键盘切分类/Tab 聚焦动作时把目标滚入可视区。横向分页/键位网格（`ShortcutMap`）改用 `services/ShortcutMapLayout.js`（列几何、分栏装箱、键位/行宽预算、翻页位置，Node 行为测试直接覆盖）：按 `pages.width` 取整列数（1280 两张 549px 列、1920 三张 485px 列，列距 40），翻页步长按整列对齐；键位行按 58% 列宽预算 `scale` 收缩而不硬切，行高不变。
4. **按压态与输入框**：`M3StateLayer` 的 ripple 按继承的四角半径做 `OpacityMask`；`StateLayer` 支持 per-corner 半径；`RippleButton`/`RippleEffect` 用 Canvas 圆角路径。禁止用矩形 clip 的 ripple 覆盖药丸/圆角表面。锁屏 `AuthCard` 药丸输入框不再挂矩形 `clip`（已由 `RippleEffect` 迁至 `M3.StateLayer`，按 `inputFrame.radius` 圆角绘制波纹，dots 在中间槽内裁切，enter 按钮圆角完全落在药丸轮廓内）；`FilePickerPathBar` 的面包屑药丸同理去掉矩形 clip，并把滚动区左右安全边距设为 8px，避免按钮圆角越出药丸轮廓。
5. **首尾圆角**：同一连通组用 `PreferenceGroup` 自动同步可见行首尾；嵌入 collapsible 头部时设 `connectTop: false`；禁止把 `last` 只绑在单一可见分支（BluetoothPairing/NetworkPage 曾出错）。插件行/仓库行 `spacing` 与页面节距统一。
6. **弹层/菜单/卡片嵌套**：内层半径 = 外半径 − padding（同心）；负 `Layout.*Margin` 对 reparent 到 popupBackground 的内容无效，不要用假出血；满幅出血需在内容层加外圆角 mask。
7. **过渡态与常驻层边界**：
   - **锁屏形变**：`CaelestiaLock.morphContainer` 保留外层的 `MultiEffect` 阴影与矩形 clip；形变/退出期（`contentMaskActive`）才在 `contentClip` 嵌套一层按 `morphContainer.radius` 的 `OpacityMask`，稳态关闭该层，不额外常驻离屏层；外层阴影不被 mask 拉伸。
   - **Dynamic Island 胶囊**：常驻 `pill` 保持半高圆角 + 矩形 `clip`，不挂离屏 mask（避免常驻层开销）。faces 必须自证安全：满幅不透明底色须用胶囊同半径（`width/2` 或 `Math.min(width,height)/2`，如 `DiLyrics` 的 `lyricsShell` 与 `DiLyricsArt` 圆盘），其余内容用安全内缩/居中（`DiIdle` 头像同心、`DiNotifs`/`DiOsd`/`DiTimers`/`DiRecording` 的边距、`DiLyrics` 的 lead/trail inset）；新增 face 由 `tests/shell/bar/test_island_safe_area.py` 静态门禁。
8. **浮窗边界（合成器契约）**：`FilePickerWindow`、`WallpaperColorPicker`、`BezierCurveLayerEditor`、`ControlCenterWindow` 都是 `FloatingWindow`（xdg-toplevel）：QML 侧保持 `color: "transparent"` + 方角满幅背景 + `CompositorBlurRegion`（`backgroundItem` 即该方角背景，半径默认 0），圆角、裁剪与输入几何归合成器。Niri 由 `plugins/niri/layout.kdl` 的全局 `window-rule`（`geometry-corner-radius 16`、`clip-to-geometry true`；`__forms__/layout/{compact,expressive}.kdl` 覆写为 12/16）加 `rules.kdl` 的 `org.quickshell` `open-floating` 规则提供；Umbriel 由 `plugins/umbriel/appearance.toml` 的 `corner_radius = 16` + `rules.toml` 的 `org.quickshell` `default_floating` 规则提供。Sway 等无窗口圆角/无 blur-region 的合成器下方角属环境限制，不是 QML mask 缺陷；在 QML 自绘圆角会在 Niri/Umbriel 上被 16px 几何再裁一次（双圆角/输入区不一致），且需要整窗离屏 mask + `Window.mask` 输入区域，故不做半成品。门禁：`tests/shell/ui/test_floating_window_corners.py` 与 `tests/shell/ui/test_file_picker_chrome.py`。
9. **验收**：静态契约见 `tests/shell/weather/test_weather_scroll_chrome.py`、`tests/shell/sidebars/test_sidebar_scroll_chrome.py`、`tests/shell/bar/test_bar_ui_radius_contracts.py`、`tests/shell/bar/test_island_safe_area.py`、`tests/shell/ui/test_rounded_viewport_masks.py`、`tests/shell/ui/test_horizontal_overflow_rows.py`、`tests/shell/ui/test_floating_window_corners.py`、`tests/shell/ui/test_file_picker_chrome.py`、`tests/shell/clipboard/test_clipboard_viewport_masks.py`、`tests/shell/runtime/test_shortcut_map_layout.py` 等；实机截图覆盖首屏、滚动中、滚到底、按压态与过渡形变期。

## 间距（8 档，两个职责）

`extraSmall 4 · small 8 · medium 12 · large 16 · largeIncreased 20 · extraLarge 28 ·
extraLargeIncreased 32 · extraExtraLarge 48`。容器内边距用 padding、元素间隙用
spacing，同阶梯不同职。

## 色彩角色（MCUT 全集 + 消费惯例）

角色命名与 material-color-utilities 的 `SchemeWithPalettes` JSON 完全一致
（caelestia `services/Colours.qml:230-305` 为全集清单）：调色板键色 ×5、中性/表面系
（`surfaceContainerLowest/Low/基础/High/Highest` 阶梯、`onSurface/onSurfaceVariant`、
`outline/outlineVariant`、`inverseSurface/inverseOnSurface`、`surfaceDim/Bright`）、
primary/secondary/tertiary 各容器系与 fixed 系、error 系；`success` 系为登记扩展。

消费惯例（契约，违反即缝合）：

- **填充**：primary/secondary（含 on* 前景）；强调容器用 tertiaryContainer。
- **分层**：surfaceContainer 五级阶梯——弹层底首选基础档，菜单 `surfaceContainerLow`。
- **描线**：outline / outlineVariant。
- **文字**：onSurface（主）、onSurfaceVariant（次）。
- **状态层**：hover 8% · focus 10% · press 10% · drag 16%（M3 标准；onSurface 墨色浸染，
  **绝不全不透明填充**）。bar 的 end4 hover 语义（mix 8%）与本条等价，统一归此口径。
- **单色源纪律**：全库颜色只经色彩角色出口，字面色值零残留；颜色变化统一走动画。

## 动效

时长档：small 200 / normal 400 / large 600 / extraLarge 1000 ms；效果系 150/200/300；
expressive 空间系 350/500/650。曲线：M3 emphasized（进出减速）/standard 家族。
bar 的 end4 `elementMove*` 家族（200/320/400）映射入上述档位。出生律的生长动画
归 expressive 空间系（锚边生长 500ms 弹性，keystone 基准）。

**动效所有权原则**：合成器负责窗口与工作区的宏观空间动画，Shell（`M3RevealContainer` / `M3Motion`）负责 Layer-Shell 面板与控件的微观动效；Umbriel 暂保留 `[animation.layers] enabled = true`（回退至 `a9191af9` 原行为）。

## Blur 与表面材质体系（Android 17 路线）

跨层光学管线与合成器分工见 [desktop-design](../desktop-design.md) §2；本节钉死 Shell 侧材质、命名空间与用户掌控权契约：

1. **为什么采纳 Android 17 而非 Android 16 全屏模糊**：官方 M3E 规范保持 App 内容区实心色阶；Android 16 QPR1 用“整屏背板糊 + 实心前景卡”适合手机但不适合 27" 桌面；**Android 17** 将模糊收敛到**每个独立悬浮容器自身（动态 Material You 染霜毛玻璃）**，内部保持「未激活微凹槽 + 激活态 100% 实心 `m3primary`」高对比，完美契合桌面多窗口空间感。
2. **表面分级（三档纪律）**：
   - **Tier 0 · 实心内容（α = 1.0，禁模糊）**：PlainTooltip（反色 4dp）、文本输入框、设置页内层表单卡片、媒体/视频/游戏。
   - **Tier 1 · 动态染霜浮壳（`Frost` 默认）**：Sidebars、Spotlight、Clipboard、Notifications、Session、Bar、Dock。暗/浅默认均标定为 `α = 0.90`（与 Umbriel 聚焦窗口默认 `opacity = 0.90` 对齐）；Bar 默认维持 `backgroundOpacity = 0.97` 且关闭默认模糊（`blurEnabled = false`）；跟随全局且显式无模糊的表面（`surfaceOverride < 0 && surfaceBlurEnabled === false`）强制升格 `α = 1.0` 实色。**模糊与边框严格正交**：模糊开关不注入或切换任何 `1px` 描边，各表面保留自身独立、静态的边框契约（Bar 服从用户 `borderWidth` 轴，Sidebar/Spotlight/Session 无自动细线）。**Shell 浮动窗（ControlCenter / FilePicker / ColorPicker）**与面板共用同一套 `M3Tokens.material` 透明度与模糊门控（Umbriel `^org\.quickshell$` 设 `opacity = 1.0` 并交回 Shell 经 `ext-background-effect-v1` 控制；`ControlCenterWindow` 单/双栏底板均按边缘锁定零双层 alpha 重叠，设置页各卡片/`ConnectedRect`/未选中 `NexusNavRow`/`NexusSearchBar` 在半透明模式下统一使用 `frostedCardColor()` 轻叠层，关模糊或 `100%` 自动回退纯实心 M3）。
   - **Tier 2 · 景深遮罩**：Lock / Overview 轻度背景景深模糊 + 语义遮罩。
3. **材质模式与预留接缝**：现行交付 **`Solid | Frost`** 两档（`M3Tokens.material`），预留 `"glass"` 枚举位零开销供后续探索（见 [delayed-decisions](../delayed-decisions.md)）；**禁止**保留零消费者的 `shellGlobalBorder*` 或仅作用于旧 `colLayer*` 的幽灵滑块 `shellContentTransparency`。
4. **两层掌控权模型（保留完整用户自定义）**：
   - **全局总控**（`Theme → Surfaces & Motion`）：材质切换（`Solid | Frost`）、背景模糊总开关（Umbriel 与 Niri 同样生效）、全局不透明度（默认自动跟随材质明暗标定，可随时切自定义 `0–100%`）、仅模糊壁纸（Niri 直控 / Umbriel 走 L1 形态槽）。
   - **逐表面覆写**：Bar、Sidebars、Spotlight、Notifications、Clipboard、Dock 均具备对称的「不透明度跟随全局/自定义 + 独立 Blur 开关」（默认全部跟随全局，零心智负担，按需细调）。
5. **Layer 命名空间唯一文法与 1px 内缩**：
   - 全部 `WlrLayershell.namespace` 收敛为三类：`nyxuri-shell-*`（交互视觉层，可接模糊）、`nyxuri-wallpaper` / `nyxuri-overview-wallpaper`（壁纸背景层，保持与既有 Niri 规则零破坏兼容）、`nyxuri-sys-*`（不可见/工具辅助层）；浮窗标题统一为 `nyxuri-{settings,file-picker,color-picker}`，由 `tests/shell/ui/test_layer_namespaces.py` 门禁锁定。
   - `CompositorBlurRegion` 对浮动圆角表面默认做 `1px` 内缩与圆角下取整补偿（Fork & Trim 自 `iNiR/SurfaceBlurRegion`），消除整数 `wl_region` 漏出毛边，并裁剪离屏区域。

## 出生律（联动的感知法律）

每个弹层/面板/抽屉必须过四条，机制可选、法律不豁免：

1. **有原点**：声明从哪生长（哪个槽位/图标/边）。
2. **有生长**：开合为生长/缩回动画（统一曲线族）；禁止凭空 fade-in 新矩形。
3. **材质连续**：打开时继承源胶囊的色/圆角/边框规格，闭合时归还。
4. **机制按最便宜够用选型**：窗内生长（已在同窗）→ 跨窗锚定几何+同文法（不同窗但
   看起来长出来）→ 同窗共生+SDF 融合（重武器，clavis `long_split.frag.qsb` 纯 QML
   ShaderEffect，D3 试点暂时放弃，恢复验证前不启用）。

## 表面来源映射表（Fork & Trim）

| 表面 | 母体 | 状态 |
| --- | --- | --- |
| settings（Caelestia Nexus + M3E 自适应） | Caelestia Nexus 美学基线 + M3E `layout.md` / `motion.md` / `transitions.md` 规范 | **D5 Phase 4 首站已收敛，待实机** |
| bar 视觉/几何 | end4-pC | B 卷基线 |
| bar 数据面/托盘 | iNiR | B9.1 已抄 |
| 字号/圆角/间距/色彩/动效数值 | caelestia tokens.hpp | 本页即契约 |
| 联动机制库 | caelestia drawers（同窗架构）+ clavis keystone（全屏窗+mask+SDF） | D3 试点（暂时放弃） |
| quicksettings / sidebar | 左侧 `dashboard` 为 M3E 一体化侧板（`SidebarSheetFrame` 32dp/`contentPadding: 0`、无框态单一 `unifiedIsland` 28dp + 贴顶透明 Primary Tabs、天气全出血 + `ToolsPane` Secondary Tabs + 连接式通知栈）；右侧 `quicksettings` 因主面板方案受阻，**暂时退回 `HEAD` 三卡悬浮基线**并将 `MediaPlayerCard` 移至底部，仅保留 6 个 M3E 分段列表子菜单 | **暂定妥协，未完工** |
| lock / session | 候选 caelestia lock/session | **D5 定母体** |
| launcher | Spotlight 居中胶囊（保留）× caelestia 列表/M3E 卡片 + caelestia 贴边抽屉可选项（`edge/`） | 已重构：去除重度工具与剪贴板耦合 |
| clipboard | 独立插件 `shell.clipboard`（iNiR 骨架 × caelestia 流体列表 × noctalia 详情预览） | 已解耦：与启动器分离 |
| OSD / 通知 | end4 岛 OSD / 既有通知链 | D5 过堂 |

## 不移植清单

- caelestia **blob C++ 形状系统**与 transparency layer 调色系统（含 tPalette 透明度分层）；
  以同色矩形 + blur + 纯 QML SDF ShaderEffect 近似（D-5 澄清：禁的是 C++，不是液态融合）。
- dux 的 Go 后端、matugen 全量联动、插件市场与 lock、Frame、哥特切角、多合成器修补层。
- caelestia per-monitor 配置层（多屏真实需求出现再议，见 delayed-decisions）。

## 清账清单（D0/D5 输入）

- ~~**字号四套并存**~~ **已清（2026-11-21，D-1 落地）**：NexusStyle 升格 commons
  全库唯一 type scale；Typography 与 `Appearance.font` 阶梯删除；字面 `pixelSize`
  275 处全迁移（映射见 Type Scale 节）；门禁 `tests/shell/ui/test_type_scale.py`。
- ~~**两份 StateLayer**~~ **已清（2026-11-21，随 D1）**：bar 私有 end4 枚举版与
  StateOverlay 退役，`ui/StateLayer.qml` 补 `dragged` 态为唯一正典；
  `RippleButton.colBackgroundToggledHover/Toggled` 死属性激活、
  `hoverOpacity` 默认链直取本页 8%/10%/10%/16%；门禁
  `tests/shell/ui/test_d1_design_unification.py`。
- ~~**tooltip 双套**（`M3ToolTip`/`PopupToolTip`）合一（D5）~~ **已清（2026-12-05）**：`M3ToolTip.qml` 与 `StyledToolTip.qml` 两个零增量包装层退役删除，全库统一为 `ui/PopupToolTip.qml`；其内容层 `StyledToolTipContent` 后并入 `PopupToolTip.qml` 内的 `TooltipContent`。
- **ui/ 单域控件归位**：
  - **已清（2026-12-05）**：`QuickToggleButton`/`QuickToggleGroup` 归入 `plugins/sidebars/quicksettings/`、`AttachedEdgeCurve` 归入 `plugins/dock/`、`PlayPauseButton` 归入 `plugins/lock/cards/`、`ThinReadOnlySlider` 归入 `plugins/settings/`；`RippleEffect` 因跨 `ui/RippleButton` + `lock/AuthCard` + `sidebars/ToolSecondaryTabButton` 三域消费，确认为真共享留守 `ui/`。
  - **已清（2026-12-06，随侧栏焕新）**：`WidgetPanel` 与 `SidebarFlickable` 仅被 `plugins/sidebars/` 消费，随侧栏 D5 焕新迁入 `plugins/sidebars/common/`；`SettingsContent` 与 `QuickSettingsSurface` 两层空壳包装退役删除；`QuickSettingsSidebar` 与 `DashboardSidebar` 保留三卡独立悬浮结构并收敛共用 `FloatingCardSurface.qml`（`colLayer0Base` 面色 / `colLayer0Border` 发丝描边 / `extraLarge 28px` 圆角 / 竖升入场，即焕新前的悬浮卡视觉语言），内部控件换血为 `iNiR` 去方言化 Fork & Trim（`AndroidQuickPanel`、`QuickToggleButton`）与 `NexusStyle`（2026-12-27 起控制中心改为统一满高侧板，见 D5-3 重做条目）。
  - **已清（2026-12-22，legacy 收口）**：`SearchSelectMenuField.qml`（720 行 legacy 选择器）退役，`CursorThemeSelect` 改为 `PreferenceSelect` 包装并继承 canonical select row 的输入区域接入；`BrailleSpinner` 并入唯一消费者 `InlineBusyIndicator`；`StyledToolTipContent` 并入 `PopupToolTip`；`MaterialSplitSlider` 并入唯一消费者 `QuickMaterialSlider`；`WavyLine` 仅余 bar 消费。
  - **待续（D5）**：其余仍在 `ui/` 的单域控件随各表面 D5 过堂进一步收口。

## 验收方式

- 契约测试逐值钉死（type scale/圆角/间距/状态层透明度）；
- 字面 `pixelSize` 与散落色值扫描门禁零残留；
- 同类组件全库一个正典（发现第二实现即合并或处决）；
- 逐表面过七条检查表：单色源 · 单几何源 · 单字号 · 单交互反馈 · 物理同窗（豁免，
  由出生律替代）· 单数据面 · **出生律**。

## M3 Expressive 演进台账（2026-12-19 启动）

- **Phase 0（已落）**：将 `abhixv/google-m3-expressive-design-skill` 21 篇官方 M3E 规范与同步脚本 + `skydashnet/material-design-3-ui-skill` 的 `anti-patterns.md` 引入自包含技能 `.agents/skills/m3-expressive/`；升级 `fork-and-trim` 与 `ui-verify`；浅克隆 `hypengw/QmlMaterial` 至 git-ignored `references/QmlMaterial/`；落地棘轮门禁 `tests/shell/ui/test_m3e_design_gates.py` 并接入 `tests/check.py` `--fast` Stop 钩子。
- **Phase 1（已落）**：
  - `shell/commons/M3Tokens.qml`：10 档 Shape + `innerRadius(outer, pad)` 光学圆角、30 档官方 Baseline/Emphasized Type Scale（含 `size/lineHeight/tracking/weight`）、纯净 M3 色彩角色（**全部采用 `m3` 前缀**，避免 Qt6 QML 同对象内 `surface` + `onSurface` 触发信号冲突导致 `onSurface` 静默落为 `#000000`；零预混合 hover 色）、0–4 级 `tonalSurface()`、8/10/10/16/12/38% 状态层常量；保留 `NexusStyle.qml` 兼容现有 `TestNexusStyleParity`。
  - **可自定义 `densityScale`**：`Appearance.densityScale`（默认 `1.0`，钳制 `[0.75, 1.25]`），`M3Tokens` 提供预设 `densityCompact: 0.85` / `densityStandard: 1.0` / `densityComfortable: 1.1`；同步新增 `Appearance.motionScheme`（`"expressive"` | `"standard"`）与 `Appearance.motionSpeedScale`。
  - `shell/commons/M3Motion.qml` + `shell/ui/{M3SpatialAnim,M3EffectsAnim,M3ColorAnim,M3Surface,M3StateLayer}.qml`（平放 `shell/ui/` 遵守 [loader-form](loader-form.md) 约束）。
  - **Qt6 动效引擎实测定案（离屏 `/usr/lib/qt6/bin/qml`）**：直接将 Compose 弹簧 `(k=800/380/200, ζ=0.6/0.8/0.8)` 喂给 Qt6 `SpringAnimation` 发生数值发散（峰值达 `2.46e+80 / 8.71e+52 / 4.81e+25`，未收敛）；而官方 M3E 拟合 `Easing.BezierSpline` 精准命中理论欠阻尼过冲（`1.090 / 1.014 / 1.019` vs 理论 `1.095 / 1.015 / 1.015`）且零尾拖、天然兼容 `qs-rs`。因此 `M3SpatialAnim` 默认采用官方 `Easing.BezierSpline`，`M3Motion` 同步保留精确 `(stiffness, dampingRatio)` 真值元数据。
  - `shell/scripts/dev/showcase/m3e_showcase.qml` + `shell/scripts/dev/showcase/render_m3e_showcase.py`：Dark/Light 双模式离屏视觉展板。
- **Phase 2（已落）**：
  - `shell/commons/M3Tokens.qml` 增补 `resolvedRadius(tokenRadius, w, h)`（避免 `shape.full = 9999` 参与形变动画时瞬跳）、`size.iconButtonXL: 40dp` 与 `stateOpacity.disabledButtonContainer (0.10) / disabledFieldContainer (0.04)`；`M3Motion.qml` 增补 `loadingMorphInterval: 650` / `loadingRotationDuration: 4666`；`M3Surface.qml` 增补四角独立圆角 `M3SpatialAnim`（均受 `_ready` 首帧守卫保护）。
  - 8 个 L3 纯 QML 正典控件平放 `shell/ui/`（零 `QtQuick.Controls`、零自编译 C++、零旧方言）：`M3Button`（XS–XL / 5 色 / Round·Square / Toggle）、`M3IconButton`（XS–XL / 3 宽 / 4 色 / Fill+Weight 双通道选中）、`M3ButtonGroup`（Standard 邻居挤压 + Connected `2dp` 取代 SegmentedButton）、`M3SplitButton`（XS–XL / 尾部 chevron 强制 Standard Scheme 180° 旋转）、`M3Switch`（52×32 / 16·24·28 手柄 / 拖拽）、`M3Slider`（XS–XL / Standard·Centered / 横竖双轴 / Stops / 6dp 间隙 / 4→2dp 手柄 / `insetIcon`）、`M3TextField`（纯 `QtQuick.TextInput` / Filled·Outlined / 浮动标签缺口 / 就地 Error）、`M3LoadingIndicator`（复用 `MaterialShapeCanvas` 7 形态序列 + 48/38dp 比例 + 隐藏停转）。
  - 门禁与验证：`tests/shell/ui/test_m3e_design_gates.py` 自动扫描全部 `M3*.qml` 零旧方言约束；新增离屏 Qt6 运行态探针 `tests/shell/ui/test_m3e_controls.py`（已接入 `tests/check.py` `_SHELL_FAST_TESTS`，~0.25s）；`shell/scripts/dev/showcase/m3e_controls_showcase.qml` + `shell/scripts/dev/showcase/render_m3e_showcase.py --suite all` 输出 Dark/Light 双模式展板。
- **Phase 3（已落）**：
  - 动效底座升级：`Appearance.reducedMotion`（默认 `false`，**Nyxuri Variant**，参考 M3 `transitions.md` §10）；`M3Motion.qml` 新增 `reducedMotion`、`shakeStepDuration: 45`（**Nyxuri Variant**）与官方退场 Spec **`exitSpatial`**（**From M3** `transitions.md` §3：`md.sys.motion.easing.emphasized.accelerate` `[0.3, 0, 0.8, 0.15, 1, 1]`，`200ms`，零过冲）；`M3SpatialAnim.qml` 新增 `property bool exiting: false` 自动切换退场曲线；`Animations.qml` 清除 7 处遗留 `Component` 动画工厂与硬编码 `300ms`；退役删除 `shell/ui/ElementMoveAnimation.qml`（17 处引用清零）。
  - 统一出生律生长容器 **`shell/ui/M3RevealContainer.qml`**（纯 QML 零旧方言，纳入 `TestM3NewPrimitivesZeroDialect`）：9 方向 `originEdge`、`grow/slide/expand` 三形态（`slide` 默认不淡化）、Spatial / Effects 严格双通道解耦、中途打断反向无卸载抖动、`controllerOnly` 与 `animatedRadius` 材质连续钩子、Reduced Motion 自动降级为温和淡入淡出。已接入 `StyledPopup`、`SysTrayMenu`、`Media`、`DockContextMenu`、`SessionPanel`、`NotificationPopupHost`、`EdgeLauncherWindow`、`ClipboardWindow`、`LauncherWindow`（`windowProgress`/`opacity` 通道分离）、`DashboardSidebar`/`QuickSettingsSidebar`/`FloatingCardSurface`、`PopupToolTip`、`StyledMenu`、`PageTransitionLayer`、`Revealer`。
  - 全库动效清账与新棘轮上限（`tests/shell/ui/test_m3e_design_gates.py`）：`NumberAnimation 419 → 27`（仅留无限线性波形/旋转、时间线性进度/播放头、高频音频频谱/VU 平滑、合并后的 `QuickSliders.SliderShake` 与锁屏跑马灯特例）、`ColorAnimation 72 → 0`、`hardcoded_duration 108 → 25`、`.createObject()` 工厂 `23 → 0`、`ElementMoveAnimation 17 → 0`、`PropertyAnimation/SpringAnimation → 0`。
  - 验证与展板：新增离屏 Qt6 运行态探针 `tests/shell/ui/test_m3e_motion.py`（已接入 `tests/check.py` `_SHELL_FAST_TESTS`）与 `shell/scripts/dev/showcase/m3e_motion_showcase.qml`（`shell/scripts/dev/showcase/render_m3e_showcase.py --suite all` 零诊断输出 Dark/Light 双模式展板）。
- **Phase 4（进行中 — Settings 首站已收敛）**：已完成 **Settings** 换血至 `M3Tokens` / `M3Surface` / `M3StateLayer` / `M3Switch` / `M3Slider` / `M3TextField`（2026-12-20）：保留 `SpotlightCatalog` 实时检索与键盘导航（`Ctrl+F`/`Alt+←`/`Esc`/方向键回车）、`ThemePage` 清零硬编码 hex 并退役删除 `ThinReadOnlySlider.qml`、纯 QML 控件去 `QtQuick.Controls`/`QtQuick.Templates`；**性能与动效精修**：`M3StateLayer` 移除 `Shape.CurveRenderer` 改为纯 GPU 批处理 `Rectangle` 按需波纹（`150ms fast`）与按需焦点环，`M3Surface` 剥离 4 套分角 `Behavior` 至 5 个实际形变调用方，`M3Switch` 轨道/滑块改纯 `Rectangle`，`M3ButtonGroup` 提升复用 `Component` 并短路 `connected` 模式计算，`M3Slider` 轨道改纯 `Rectangle` 且 centered/valuePill 按需 `Loader`，`Preference*` 取消 800px 表单行按压四角弹跳（遵 `anti-patterns.md`）并按需 `Loader` 重置按钮；**M3 自适应 List-Detail 与美学统一**：`ControlCenterWindow` 回归通透两区架构（`BlurService.backgroundColor(m3surface)` + `m3surfaceContainerLow` 左栏，零套娃 `detailSheet` 与零重复 `topAppBar`），完整遵循 `layout.md` 四级断点（`<600dp` 16dp 单栏 / `600–839dp` 24dp 单栏 / `840–1199dp` 24dp 双栏 280–360dp / `>=1200dp` 24dp 双栏 320–412dp），窄屏通过 `NexusPageBase.showCompactBack` 复用唯一 `tonal` 圆形返回键（`GeneralBarPage`/`ConnectedDevicesPage` 透传并支持 `handleBack()`），切页采用并行异步孵化 + `schemeOverride: "standard"` 非弹跳轻移淡入（遵 `transitions.md`）；`NexusNavPane`/`NexusNavRow` 回归纯几何分组（单栏隐藏激活态指示器）与柔和统一 `m3secondaryContainer` 圆徽章；`ConnectedRect` 回归 `28dp` 鹅卵石圆角，`PreferenceHeader` 与行原子回归桌面自然行高与 `bodyMedium/labelSmall` 字阶；棘轮上限同步下调（`metrics_refs 240→224`、`appearance_rounding 171→162`、`hardcoded_radius 47→36`、`hardcoded_spacing 232→222`）。待续：Sidebars/Notif/OSD → Launcher/Clipboard → Lock/Power/Wallpaper → Bar/Dock。
- **Phase 5（变体旋钮已落，待实机）**：`PersonalizationConfig` + `ThemeService` 持久化并实时桥接 `shellDensityScale`、`shellMotionScheme`、`shellReducedMotion`（与已有 `shellCornerRadiusScale` 汇合），在 `ThemePage` 新增「界面与动效（`theme.section.m3-expressive`）」分组实时联动。
- **D5-Pre 底座重整（2026-12-26 已落）**：
  - **`shell/ui/` 语义分区**：拆出 `shell/ui/m3/`（`import qs.ui.m3 as M3`，18 个纯 QtQuick 正典件，去 `M3` 前缀；零 `Qt5Compat` / 零 `QtQuick.Controls` / 零 `Quickshell` / 零裸 `Text {` / 零 `width: implicitWidth`）、`shell/ui/preferences/`（13 个表单分子）、`shell/ui/legacy/`（14 个待清零旧控件隔离区，随 Phase 4 逐域归零即删），保留 `shell/ui/shapes/`（`SHAPES_QML_PATH`）。删除零消费者的 `M3SplitButton.qml`；18 个严格单域文件归位所属插件（`plugins/bar/components/` 9、`plugins/sidebars/common/` 5、`plugins/settings/components/` 3、`plugins/launcher/` 1）。`shell.qml` 顶层闭包注册 `qs.ui.m3` / `qs.ui.preferences` / `qs.ui.legacy`。
  - **退役 3 个死/单域代币单例**：删除 `shell/commons/Sizes.qml`（归入局部常量/`Appearance.sizes`）、`shell/commons/M3Palette.qml`（胶囊配色下沉 `plugins/bar/host/BarPalette.js`，改读纯净 `M3Tokens.color`）、`shell/commons/Animations.qml`（全数收口 `M3Motion` 并清理 `Appearance.animation*` 桥接）。
  - **L1/L2/L3 规范纠偏（吸收 `QmlMaterial` 纯 QML/JS 精华，零 C++）**：
    - `M3Tokens` 补 `font` 桥接、`elevation`（0–5 级）+ `shadowSpec()`、不随密度缩放的 `focusRing*` 常量，并将 `size.touchTarget` 锁死为 `Math.max(48, root.dp(48))`；`M3Motion` 补窗口可见性门控 `activeFor(item)`。
    - 新增 `m3/Label.qml`（30 档 Baseline/Emphasized 排版原语，规避 `QtQuick.Text` 遮蔽）、`m3/Elevation.qml`（按需 `QtQuick.Effects.RectangularShadow`）、`m3/FocusIndicator.qml`（Fork & Trim 双描边 3dp `secondary` + 1dp `onSecondary`）、`m3/MorphSurface.qml`（集中 4 角 `SpatialAnim`）、`m3/ButtonSurface.qml`（共享薄壳）；`ConnectedRect` 改继承 `M3.MorphSurface`。
    - 重写 `m3/StateLayer.qml`：遵守 M3 单状态层规则（启用 ripple 时 `tintLayer` 不叠 `pressedOpacity`），彻底移除 `Qt5Compat.GraphicalEffects` 与离屏 FBO，改用按需纯 Qt6 `Shape` + `RadialGradient` 圆角波纹 + `FocusIndicator`。**Qt6 硬件 RHI 避坑**：`Shape` 必须设 `asynchronous: false` + `preferredRendererType: Shape.CurveRenderer`，且带 `fillGradient` 的 `ShapePath` 禁止设 `fillColor: "transparent"`（`offscreen` 软件后端会忽略并照常绘制，而硬件 GPU `GeometryRenderer` 会将 `alpha == 0` 整块剔除为 0 像素）；验证 `Shape` 渲染必须加跑真实 Wayland GPU RHI 探针。
    - 修复既有 7 控件：`Button`（`ButtonSurface` + `Label`、`elevated` 真实阴影 1→2→0、`text` 变体 12dp 水平内边距）、`IconButton`（`ButtonSurface`）、`ButtonGroup`（修通声明式子控件挤压与选中 + Connected `fillWidth`）、`Switch`（轨道级 `FocusIndicator` + `activeFor`）、`Slider`（自适应气泡宽、竖向气泡侧挂不遮手柄、非拖拽跳转/步进 `SpatialAnim`、`ClosedHandCursor`）、`TextField`（Fork & Trim `OutlineTextFieldShape` 真透明边框缺口，删除 `labelBackgroundColor` 伪遮罩、语义 2dp 光标）、`LoadingIndicator`（`activeFor`）。
  - **门禁棘轮升级**（`tests/shell/ui/test_m3e_design_gates.py`）：`sizes_refs` / `m3_palette_refs` / `animations_refs` 钉死 `0`；新增向下棘轮 `nexus_style_refs: 1071`、`legacy_ui_imports: 96`；`metrics_refs 224→219`、`appearance_rounding 162→156`、`hardcoded_duration 25→23`、`hardcoded_radius 36→35`、`hardcoded_spacing 222→209`。
- **D5-2 Settings + Wallpaper + Power + `ui/preferences/` 收净 & 首批删旧件（2026-12-26 已落）**：
  - **对标 `QmlMaterial` 纯 QML 精修**：`M3.Button` / `M3.IconButton` 新增语义 `tone`（`default` / `error` / `onErrorContainer`），`outlined` 描边改为清晰的 `m3outline`，非选中态 `outlined`/`text`/`elevated` 状态层改用 `m3primary`；`M3.StateLayer` 径向波纹增加向心漂移（`0.45`）并柔化外缘渐变（`0.65→0.95`）；`M3.TextField` 透传 `validator`/`inputMethodHints`/`editingFinished()`；`M3.LoadingIndicator` 最小尺寸放宽至 `16dp`。
  - **目录净减法**：`SplitMenuButton`（已基于 `M3.Surface`+`M3.StateLayer`）清理 `Fonts.*`/裸 `Text` 后晋升至 `shell/ui/SplitMenuButton.qml`；清净 `AccountProfileHeader`、`DefaultLockContent`（保持无 IME 契约）、`BluetoothPairingPrompt`、`IslandPage` 共 4 处跨域尾巴后，**物理删除** `shell/ui/legacy/{ButtonLabel,InlineBusyIndicator,MaterialFilledTextField}.qml`（`legacy/` `14→10`）。
  - **四域归零门禁**：`plugins/settings/`、`plugins/wallpaper/`、`plugins/power/`、`ui/preferences/` 全部达成 `0 import qs.ui.legacy` / `0 NexusStyle.` / `0 Metrics.`（`OutlinedTextField` 改写为 `M3.TextField` 薄封装，`MaterialStepper` 换血为 `M3.Surface`+`M3.StateLayer`+`M3.Label`，`WallpaperPage` 全部按钮组迁入 `M3.ButtonGroup`，`SessionPanel` 补齐按压坐标涟漪），并写入 `test_completed_d5_surfaces_stay_zero_legacy` 防反弹。
  - **棘轮下压**：`legacy_ui_imports 96→70`、`nexus_style_refs 1071→862`、`metrics_refs 219→198`、`appearance_rounding 156→140`、`appearance_spacing 71→69`、`number_animation 27→25`、`hardcoded_duration 23→21`、`hardcoded_radius 35→33`、`hardcoded_spacing 209→192`。
- **D5-3 Sidebars M3E × Android 16 QPR1 二次彻底重构 + `NotificationContent` 归零（2026-12-26 已落）**：
  - **可开关外框侧板（`SidebarSheetFrame`）**：新增 `sidebar.framed`（默认 `true`），开启时为统一 `28dp` 圆角 `m3surfaceContainerLow` 侧板（`12dp` 内边距，同心内角 `16dp`），关闭时为无框悬浮模式（各区块各自承载 `FloatingIsland` 与独立 `blurItem`，预留毛玻璃接缝）。
  - **控制中心（`quicksettings`）**：废除旧类 iOS 双竖直胶囊 `VerticalCapsuleSlider` 与 548dp 暗改宽度，改为诚实可配的 Android 16 QPR1 窄长列（默认 `400dp`，支持 `340–560dp` 与 `auto`/`full` 高度模式）。顶部 `ControlSlidersBlock` 改用正典横向 `M3.Slider (size: "m")`（扩展 `activeColorOverride` / `activeOnColorOverride` / `markerRatio` / `locked` / `resetRequested`，含亮度 30% 双区与音量 150% `m3tertiary` 超驱）；`ControlTileGrid` / `ControlTile` 激活态统一全幅 `m3primary` + `Full↔16dp` 形变（2×1 切分磁贴改为真 M3E Split 双半体 `2dp` 缝），移除常态 `1px` 描边并补显式单点编辑角标；`ControlFooterBar` 改为全宽底栏，右侧 `M3.ButtonGroup (standard, s)` 承载 3 个独立 `40dp` 圆形 `tonal` 按钮（编辑/设置/`error` 语义电源）。
  - **6 个子菜单全面换血**：物理删除 `SettingsSection` 与 `GammaControlPage`，新建 `SectionLabel` + `SegmentedGroup`（`2dp` 缝、`16dp` 外角、`4dp` 内角、高亮态全角 `16dp` + `m3primaryContainer`）；`WidgetPanel` 内置真实动画 `busy` 进度条与底部 `footer` 槽；清零全部 `scale: 0.8/0.85` 缩放 `M3.Switch`；Bluetooth 将信任/唤醒/忘记收入 `more_vert` 菜单，Audio/Microphone 设备改单选列表，NightMode 精简重写且完整保留 `DisplayColor` 全部定时/经纬度功能。
  - **左侧信息栏（`dashboard`）**：恢复默认 **`left`**（可配 `dashboardWidth` 默认 `420dp`），彻底删除旧三卡悬浮与贴底 `InfoToolDrawer` 空洞，顶部改用 `M3.ButtonGroup (connected, s, fillWidth)` 三段切换 **「通知 | 工具 | 天气」**；`NotificationList` 去外框嵌套与底部假禁用三按钮条（删除 `NotificationStatusButton`），操作迁至顶部；新建 `ToolsPane` 释放全宽全高，物理删除 `ToolSecondaryTabBar` / `ToolSecondaryTabButton`，`TodoWidget` / `TimerWidget` 清零 `QtQuick.Controls` `TabBar`/`SwipeView`。
  - **归零门禁与棘轮下压**：`plugins/sidebars` 与 `services/NotificationContent.qml` 锁定 `ZERO_LEGACY_DIRS` / `ZERO_LEGACY_FILES`（0 `import qs.ui.legacy` / 0 `NexusStyle.` / 0 `Metrics.`）；`legacy_ui_imports 62→33`、`nexus_style_refs 720→483`、`metrics_refs 198→119`、`appearance_rounding 136→103`、`appearance_spacing 69→53`、`number_animation 25→22`、`hardcoded_duration 21→17`、`hardcoded_radius 33→32`、`hardcoded_spacing 189→151`。
  - **阶段性妥协与拆留（2026-12-26，已被 2026-12-27 重做取代）**：右侧控制中心实验性主面板（`ControlTile`/`ControlTileGrid`/`ControlSlidersBlock`/`ControlFooterBar`/`ControlDetailHost` 与 `quickSettingsSliderLayout`/`quickSettingsHeightMode`/`quickSettingsWidth`）撤回至 `HEAD` `FloatingCardSurface` 三卡基线，并将 **`MediaPlayerCard` 移至最下方**（`primarySurface → secondarySurface → mediaSurface`，展开子菜单时预留媒体卡高度）；暂保留 6 个 M3E 分段列表子菜单与媒体卡 `172/124dp` 柔和渐变微调。左侧 `dashboard` 锁定 `ZERO_LEGACY_DIRS`（`plugins/sidebars/dashboard`），顶部 Tab 栏改为**单轨道平滑滑动药丸指示器**（无框模式 `showTrack: false` 直接复用 `switcherIsland`），修复 `zh_CN.toml` 重复键 `"Focus"`；棘轮上限保持低于 `HEAD`（`metrics_refs: 132`、`appearance_rounding: 108`、`appearance_spacing: 53`、`number_animation: 23`、`hardcoded_duration: 17`、`hardcoded_radius: 32`、`hardcoded_spacing: 154`、`nexus_style_refs: 535`、`legacy_ui_imports: 38`）。
  - **左侧栏一体化 Primary/Secondary Tabs（2026-12-26，暂定检查点）**：移除悬浮胶囊轨道与 16dp 断层，`SidebarSheetFrame` 改 `contentPadding: 0`、无框态将 4 个分离浮岛合并为唯一 `unifiedIsland`（28dp，单一 blur 锚点）；`DashboardSidebarContent` 改为共享底面的 M3E Primary Tabs（56dp、透明底、1dp 贴底细线、3dp 顶圆角双边弹性滑动指示条、顶部 8dp / 左右 12dp 安全几何内缩避开 32/28dp 圆角）；`WeatherView` 新增 `embedded` / `topChromeInset` 让天空渐变全出血至 Tab 背后并消除 `30dp` 内层圆角与双层描边，Tab 墨色与分隔线通过 `M3.ColorAnim` 随 `headerInk` 昼夜自适应；`ToolsPane` 借助 `InfoDrawerState.selectedTab (0/1/2)` 将多层 `FilterChip` 叠放合并为单一 M3E Secondary Tabs 行（`Planner | Pomodoro | Stopwatch`，40dp + 2dp 滑动下划线），`TimerWidget` 退化为纯快捷键宿主，`TodoWidget` 头部改用轻量 `M3.Button`。仍待收尾：`WeatherHeader` 白天蓝天图标对比度。
  - **控制中心 Android 16 Desktop 重做（2027-01-01，已落）**：紧致无描边圆角卡片（`SidebarSheetFrame` 去掉 `1px` 描边，暗/亮统一温润 `m3surfaceContainerLow` 承托面，预留透明磨砂调整口）。顶部极简工具条无标题/时钟/电池（左裸 `edit`/`settings`，中 2s 1×1 瞬态提示，右低调凹槽 `power` 胶囊）。两条无表头 `M3.Slider (m, insetIconAnchor: "end")` 分别并排 `44dp` 伴随快捷按钮（亮度右侧 `Night Mode` 切换 / 右键进详情，音量右侧 `tune` 进 `audio` 详情）；滑块右键在独立兄弟 `MouseArea` 切锁定（锁住变 `lock` 并保留拖动抖动），`HoverHandler` 被动出提示。`QuickToggleButton` 基于 `QmlMaterial/QuickTile`、`dux-shell/CcTile`、`end4-pC/AndroidQuickToggleButton` Fork & Trim：去分体缝与 `chevron_right`，暗色未激活采用压暗半透凹槽 `Qt.alpha(m3scrim, 0.30)`（`dualTarget` 内嵌 `iconBox` 为 `0.24`），亮色 `Qt.alpha(m3onSurface, 0.05/0.06)`，激活态沿用 `m3primary`/`m3onPrimary` 与严同心形变（双目标关 `34/26` ↔ 开 `24/16` ↔ 按下 `16/8`；单目标关 `34` ↔ 开 `20` ↔ 按下 `12`；`settled` 首帧门控）；编辑态接 `DragHandler` 换位（`QuickToggleConfig.swap`）+ `PathAngleArc` 缩放柄（`setSize`）+ 右上移除徽标，`Reset` 回归未启用托盘顶部；`AndroidQuickPanel` 固定 4 列 `baseCellWidth` 左对齐并补齐 `Layout.fillWidth` 占位。媒体卡移出 QS 边框，作为下方 `12dp` 的独立无描边 `FloatingIsland`（`mediaIsland`，仅 `MediaService.active !== null` 显示并预留高度、纳入 `containsPoint` 与模糊锚点）。
- **D5-4a Launcher 全面换血与 Spotlight M3E 几何统一（2026-12-27 已落）**：
  - **18 个 QML 文件清零**：`shell/plugins/launcher/`（含 `views/` 与 `edge/`）全部清零 `import qs.ui.legacy`（6→0）、`NexusStyle.`（98→0）、`Metrics.`（2→0）、`Appearance.colors.`（65→0）、`colLayer*`（3→0）、`Appearance.rounding` / `Appearance.interaction`、`hardcoded_duration`、`hardcoded_spacing`、`QtQuick.Controls.Material`、`BusyIndicator`（迁 `M3.LoadingIndicator`）与裸 `Menu`（迁 `StyledMenu`/`StyledMenuItem`）。`StateLayer` / `IconButton` 全面换血为 `M3.StateLayer`（接 `startRipple`/`finishRipple`/`clearRipple`）与 `M3.IconButton` + `PopupToolTip`；列表副标题、分类提示、空态副文与 `EdgeSearchBar` placeholder 由 `m3outline` 纠偏至 `m3onSurfaceVariant`。
  - **Spotlight 胶囊与结果卡 M3E 几何/材质统一**：`searchHeight` 收至 M3 SearchBar 标准 `56dp`（`searchHorizontalPadding: 16dp`、`iconSize: 24dp` 居中对齐半圆端点），`resultGap` 对齐 M3 窗格间距 `24dp`（`resultTopOffset: Math.max(0, resultGap - effectBleed)` 保留胶囊阴影呼吸感），结果面板圆角对齐 M3 SearchView `extraLarge (28dp)` + `resultPadding/wallpaperPanelPadding: 12dp` → 同心内角 `16dp`（`M3Tokens.innerRadius` 并透传给 `AppGridView`/`CaelestiaResultList`/`ExpressiveListItem`/`WallpaperGridView`；Edge 抽屉显式传入 `28 - 16 = 12dp` 保持严同心）；移除结果面板多余 `1px` 描边，与 SDF 搜索胶囊统一为无框通透表面 + `MultiEffect` 阴影；列表行高与图标对齐 M3 List 规范（`56dp` 行高、`40dp` 图标、`16dp` 左右边距、`12dp` 间距、`2dp` 行距）。
  - **归零门禁与棘轮下压**：`plugins/launcher` 加入 `ZERO_LEGACY_DIRS`；`metrics_refs 132→130`、`appearance_rounding 108→107`、`hardcoded_duration 17→16`、`hardcoded_radius 32→31`、`hardcoded_spacing 154→153`、`nexus_style_refs 535→437`、`legacy_ui_imports 38→32`。
- **D5-4b Clipboard(8) + Lock(3) 换血、锁屏 `Metrics` 下沉与删旧件（2026-12-27 已落）**：
  - **M3 基座最小增量**：`M3.ButtonGroup` 补 `segmentItemAt(index)` 供 `HorizontalFadeFlickable.revealItem` 定位选中分类；`M3.IconButton` 补 `expandTouchTarget`（默认 `true`，仅在紧凑多键悬浮条关闭 48dp 热区外扩防邻键抢点）。
  - **Clipboard 全面清零**：`shell/plugins/clipboard/` 12 个含债文件清零 `import qs.ui.legacy`（8→0）、`NexusStyle.`（169→0）、`Appearance.colors.`（96→0）、`colLayer*`（2→0）、硬编码 `spacing`（2→0）与无用 `QtQuick.Controls`；分类栏迁 `M3.ButtonGroup (connected, xs, tonal, selectionRequired)` 并以 `syncSelectedIndex()` 防止点击打断声明式绑定；列表/瀑布流/预览面板全面接 `M3.StateLayer` 坐标涟漪、`M3.LoadingIndicator`、`M3.Label`、`M3.Button`、`M3.IconButton` + `PopupToolTip`，保留全部圆角视口 `OpacityMask` 与 `sourceSize` 解码边界。
  - **Lock 全面清零 + `Metrics` 下沉**：新建局部单例 `shell/plugins/lock/LockMetrics.qml` + 纯单例 `qmldir`，从 `shell/commons/Metrics.qml` 物理移除全部 20 个 `lock*` 属性；`plugins/lock/` 清零残余 `import qs.ui.legacy`（2→0）、`Metrics.`（99→0）、`NexusStyle.`（30→0）、`Appearance.colors.`（105→0）、`colLayer*`（14→0）、`Appearance.rounding`（3→0）、`QtQuick.Controls`/`Material`（2→0）、硬编码 `duration`（4→0）、硬编码 `radius`（3→0）、硬编码 `spacing`（27→0）。`AuthCard` `BusyIndicator` → `M3.LoadingIndicator`、`RippleEffect` → `M3.StateLayer`（保持 `inputFrame` 无矩形 `clip` 与 `PasswordCapture` 零 IME 契约）；`DefaultLockStatus` 深色遮罩上 `MediaButton` 重写为 `Item` + `M3.StateLayer`（浅墨不抢焦点）；`PlayPauseButton` 清理 11 个死动画参数；修复 `WeatherCard` 析构悬空 `weatherRefreshTimer.stop()`。
  - **物理删除 3 个归零旧件（`legacy/` 8→5）**：删除 `shell/ui/legacy/{ActionButton,MaterialLoadingIndicator,StyledButtonGroup}.qml`（`RippleEffect` 仍被 `legacy/RippleButton` 内部引用留待 D5-5）。
  - **归零门禁与棘轮下压**：`plugins/clipboard` 与 `plugins/lock` 加入 `ZERO_LEGACY_DIRS`；`metrics_refs 130→22`、`appearance_rounding 107→101`、`number_animation 23→22`、`hardcoded_duration 16→11`、`hardcoded_radius 31→28`、`hardcoded_spacing 153→124`、`nexus_style_refs 437→236`、`legacy_ui_imports 32→22`。
- **D5-3 收尾 + D5-5 全库归零与退役删除（2027-01-01，已落）**：
  - **`WeatherHeader` 白天对比度修复**：`M3.IconButton` 增可选 `contentColorOverride`（遵循 `M3.Slider` `*Override` 约定，`.a > 0` 生效并联动禁用态透明度与状态层墨色）；`WeatherHeader` 两个标准操作按钮接入 `root.headerInk`，`WeatherView` 提高白天 `headerInk`（`0.88→0.92`）与 `headerInkMuted`（`0.62→0.78`），`clear_day`（`#7fc5e5`）下图标对比度 `1.12:1→7.02:1`、`muted` `2.50:1→5.08:1`。
  - **末批迁移与物理删除**：重写 `plugins/dock/DockButton.qml`、`DockContextMenu.qml`、`ui/WallpaperActions.qml`、`services/FilePicker{ToolButton,PlacesSidebar,PathBar,ActionBar,Window}.qml` 为纯 `M3.Surface`/`M3.StateLayer`/`M3.IconButton`（保持 `FilePicker` 单击选中/双击打开与圆形药丸无矩形 `clip` 契约）；迁移 `ui/`、`services/cards/`、`services/surfaces/`、`commons/cards/`、`plugins/regionselector/`、`shell.qml`、`probe-bar.qml`、`probe-thirdparty/` 与 `render_m3e_showcase.py`/`render_readme_shots.py` 中的 `NexusStyle.`、`Metrics.` 与 `qs.ui.legacy`；物理删除 `shell/ui/legacy/`、`shell/commons/NexusStyle.qml`、`shell/commons/Metrics.qml`。
  - **棘轮归零与门禁同步**：`ZERO_LEGACY_DIRS` 纳入 `plugins/dock`、`plugins/regionselector`、`ui`、`services`；`legacy_ui_imports: 0`、`nexus_style_refs: 0`、`metrics_refs: 0`、`appearance_rounding 73→39`、`hardcoded_spacing 120→118`；同步更新 `test_type_scale.py`、`test_preference_atoms.py`、`test_plugin_manifests.py`、`test_file_picker_chrome.py`、`test_shell_architecture.py`、`test_d1_design_unification.py`。
  - **展板脚本修复与视觉自审**：修复 `render_m3e_showcase.py` 缺失的 `nav/`/`NexusNavMath.js`/`qs.ui.effects`/`qs.ui.containers` 映射并移除 `legacy/`/`NexusStyle.qml` 引用，`--suite all` 全部 8 张 Light/Dark 离屏展板零错误渲染，目测 `m3e-controls-{dark,light}` 与 `m3e-settings-dark` 通过。
- **M3 PlainTooltip 重铸与全局减法剪枝（2027-01-02，已落）**：
  - **全局唯一仲裁 `TooltipCoordinator`**：新增 `.pragma library` JS 模块 `shell/ui/containers/TooltipCoordinator.js`（零 Singleton 开销、O(1) 直接回调抢占，无每实例 `Connections` 广播），保证全屏同一时刻最多 1 个活跃 Tooltip；冷悬停延迟 **`500ms`**，离开后 `300ms` 窗口内移至相邻控件热切换缩至 **`120ms`**；锚点 `pressed` 或析构立即取消。
  - **M3 PlainTooltip 精确规格（`shell/ui/containers/PopupToolTip.qml`）**：完全不透明 `m3inverseSurface` / `m3inverseOnSurface`（移除 `Appearance.backgroundOpacity` 与 `CompositorBlurRegion`），`CornerExtraSmall (4dp)`，内边距 `8dp×4dp`，最小单行高 `24dp`，最大宽度 `240dp`，距锚点 `4dp`（仅朝锚点侧留缝），正典 `M3.Label (bodySmall, applyLineHeight: true)`；废弃 `width/height: 0` + `clip: true` 弹性撑开裁字，改用 `scale (0.92 → 1.0)`（`M3.SpatialAnim`, `standard`, `fast`）+ `opacity`（`M3.EffectsAnim`, `fast`）退场完成后再卸载 `Loader`；`reducedMotion` 降级为纯淡入淡出。
  - **智能锚点定位与翻转**：默认锚定上方（`Edges.Top`），仅顶栏向下（`BarContent.qml` 声明 `popupEdge: root.axes.position || "top"`），底/左/右栏朝屏内弹出，并启用 `PopupAdjustment.Slide | PopupAdjustment.Flip`；移除 `ScrollHint.qml` 手写 500ms 延迟补丁。
  - **防滥用红线与减法剪枝**：PlainTooltip 仅限**纯图标按钮、紧凑 Bar/Dock 图标与状态胶囊、截断标题**，严禁挂在带文字按钮、滑块、宽磁贴、整张卡片、错误横幅或长文本歌词胶囊上，禁塞多行操作说明书。已删除 `QuickSliders` 滑块说明、`AndroidQuickPanel`/`QuickToggleButton` 2×1 磁贴与多行提示、`MediaPlayerCard` 播放键、`TemplateGridSection` 整卡/行多行路径提示（及 `entryTooltip` 死代码）、`InlineStatusBanner` 3 处整条横幅 hover（改为低调 `detail` 副文行）、`BarSectionGrid.overflowToggleBtn` 长句提示与 `DiLyrics` 3 行歌词提示。
  - **门禁与探针**：新增离屏 Qt6 运行态探针 `tests/shell/ui/test_m3_tooltip.py`（已接入 `tests/check.py` `_SHELL_FAST_TESTS`），并在 `tests/shell/ui/test_m3e_design_gates.py` 锁定 `PopupToolTip.qml` M3 契约。
  - **空闲态零常驻极瘦化（2027-01-02，已落）**：移除常驻 `tooltipLoader`/`fallbackLoader`/`stateTimer`，改为悬停按需 `Component.createObject(root)` + 关闭/析构即 `.destroy()`；`contextualEdge`、`M3Tokens` 显示默认值与 `text.trim()` 全部惰性化/短路；离屏 200 实例基准 **`65 µs → 20 µs`（`13ms → 4ms`）**、`children: 2→0`、`loaders: 2→0`、`timers: 1→0`；静态 `loaders` 上限收紧至 `141`。
- **United Design Stage 2 — `M3Tokens.material` 动态染霜与高性能门控（2027-01-02，已落）**：
  - **L1 材质底座（`shell/commons/M3Tokens.qml`）**：新增纯 `QtObject` 子对象 `material`（零 `Quickshell`/服务依赖），内部保留 `Solid | Frost` 与 `"glass"` 接缝（UI 砍掉与「背景模糊」3/4 重叠的「表面材质：实色 | 染霜」行，收口为单一「背景模糊」开关 + 「跟随默认不透明度」/ 手动滑块）；默认暗/浅均为 `0.90`（对齐 Umbriel 聚焦窗口默认），无模糊时自动升格 `α = 1.0`。后续按 B1 将模糊开关与边框彻底解耦，移除全部自动 `1px` `rim` API。按 C2 让 Shell 浮动窗（ControlCenter / FilePicker / ColorPicker）接回 `M3Tokens.material`（Umbriel `^org\.quickshell$` 设 `opacity = 1.0` 交回 Shell 控制；`ControlCenterWindow` 左右底板零重叠 + `frostedCardColor()` 轻叠层统一质感），使 `透明与模糊` 三个选项对面板与设置窗均实时生效且无黑砖贴灰雾割裂。
  - **两层掌控矩阵与删死旋钮**：删除 `shellGlobalBorderEnabled` / `shellGlobalBorderOpacity`（含 Schema、Config、Codec、ThemeService、Appearance、设置页与 3 条死 i18n 键）；`shellBackgroundOpacity` 默认 `-1`（跟随全局材质），`BarDefaults.DEFAULTS.backgroundOpacity` 与 `nyxuriDefault` 预设回定为 `0.97`（`blurEnabled: true`）；补齐 `[notifications].blurEnabled`、`[clipboard].{opacity,blurEnabled}`（剪贴板脱离 `spotlight*`）与 `[dock.options].opacity`；6 大表面（Bar / Sidebars / Spotlight / Notifications / Clipboard / Dock）全部对称暴露「跟随主题不透明度 + 自定义滑块（`onMoved` 预览零写盘 / `onCommitted` 单次落盘）+ 独立 Blur 开关」。
  - **Tier 1 表面迁移与性能加固**：全量 Tier 1 表面（Bar / Sidebars / Launcher / Clipboard / Notifications / Dock / Session / ControlCenter / FilePicker / WallpaperColorPicker / DesktopCards / StyledPopup / SysTrayMenu / MaterialDialog）统一接管 `M3Tokens.material` 与稳态模糊门控（`notifReveal.settled` / `menuReveal.settled` / `windowProgress >= 0.98`）；`CompositorBlurRegion` 新增 `regionTrackingActive` 惰性生命周期（未激活时销毁全部动态 `Region`/`TransformWatcher`/`insetProxy` 并清零 `BackgroundEffect.blurRegion`，且按需创建 `clipTransformWatcher`），并在 `commit`/`clear` 补齐析构期 `BackgroundEffect` 空防护（经 `probe-bar.sh` 实机销毁路径验证 `logErrors: []`）。
  - **门禁**：新增离屏 Qt6 探针 `tests/shell/ui/test_m3_material.py`（验证完整真值表、惰性对象计数 `0 ↔ 1`、`shellGlobalBorder*` 清零与 6 表面对称契约）。
