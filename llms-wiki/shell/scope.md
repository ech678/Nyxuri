# Nyxuri Shell 范围边界与硬拒绝清单 (Scope)

> 本页是 Nyxuri Shell 的减法闸门，以 `shell/AGENTS.md` 与 [ROADMAP](../../ROADMAP.md) 为准。
> 新增功能或移植上游参考树前，先过这四问：**真高频日用吗？能冷启动隔离吗？不破坏纯 QML/JS 与原版 Niri 基线吗？不和现有表面重叠吗？**

## 明确不做（Hard Reject）

经审计 `references/` 全部参考仓（`caelestia`、`dux-shell`、`end4-pC`、`iNiR`、`noctalia`、`noctalia-legacy-v4`、`QmlMaterial`、`umbriel`）及社区实践，以下方向**默认拒收进宿主核**：

- **AI 与内容消费**：AI 聊天侧栏、LLM token 用量监控、语音助手、专为 API key 建的 keyring、Anime/Booru 图库、足球比分、新闻 RSS、内置 YouTube Music 客户端。
- **装饰性玩具与低频彩蛋**：桌面吉祥物/贴纸 GIF、锁屏 neofetch/天气大卡片、元素周期表、日语词典、后台常驻/收起仍重绘的天气粒子、20+ 花哨壁纸过渡 shader、Metaball C++ Blobs、曲线可视化编辑器、`ZenPalette` 2D 渐变玩具。
- **重型监控与自我膨胀**：ScreenTime 前台窗口监控数据库、数字健康强打断浮层、内置巨型 Onboarding 向导、壳内 Git 自更新器/Changelog/遥测、2,600 行 EasyEffects EQ UI、独立多进程 Go/C++ 守护进程。
- **高耗电常驻视觉**：默认常驻 `mpvpaper` 视频壁纸、常驻全屏 cava 可视化、4 边常驻窗口边框。
- **越界行为**：任何解析并改写用户手写 `.kdl`/`.lua`/`.toml` 配置的服务（违反 [config-boundary](../config-boundary.md)）；绕过能力旗标泄漏单一合成器方言（GLSL pool、layer rule 私有语义等）进宿主核。
- **重复表面**：第二套锁屏、第二套启动器、手写文件选择器、多代遗留栈并存、塞满 26 个面的大杂烩动态岛。

## 允许且保留的核心范围

- 灵动岛主时钟 `HorizontalClock`（`DiIdle.qml` 现用）
- Shell 内插件管理界面与运行时注册表
- 独立 M3E 表面、原生 CLI（`pactl`/`wpexec`/`pidof`/portal）组合能力、以及经验证的纯 QML/JS Fork & Trim 移植
