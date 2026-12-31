# Nyxuri Shell 命名文法与重名约束

> 统一 `shell/` 的文件后缀、目录边界与允许的同名例外，让文件名本身就是职责说明书。

## 后缀文法

| 后缀 | 形态 | 职责 | 典型目录 |
| --- | --- | --- | --- |
| `*Service.qml` | `pragma Singleton` | 长期运行态、外部进程/IPC/系统状态编排 | `services/<domain>/` |
| `*Store` / `*Config` / `*State` / `*Preferences` | `pragma Singleton` | 持久化配置或会话状态真相（无 UI） | `services/` |
| `*Math.js` | `.pragma library` | 纯数学/几何/布局/解析函数，零副作用 | `commons/lib/`, `services/<domain>/`, `plugins/**/` |
| `*Model.js` | `.pragma library` | 纯数据结构与视图投影（过滤/排序/分组） | `commons/lib/`, `plugins/**/` |
| `*Policy.js` | `.pragma library` | 纯规则/校验/权限/路由表决策 | `commons/lib/`, `services/<domain>/` |
| `*Protocol.js` / `*Parser.js` | `.pragma library` | 外部协议帧、IPC JSON、文件格式解析 | `services/<domain>/`, `plugins/<compositor>/` |
| `*Surface.qml` | `Item` / `PanelWindow` / `ShaderEffect` | 无业务逻辑的独立视觉渲染面或合成层 | `services/surfaces/`, `plugins/**/` |
| `*Host.qml` | `Scope` / `Loader` | 插件顶层装配入口（对应 `manifest.toml` `[entryPoints]`） | `plugins/<domain>/` |
| `*Page.qml` | `Item` | 设置页或路由顶级视图 | `plugins/<domain>/pages/`, `plugins/settings/` |
| `*Section.qml` | `Item` | 页面内独立分组区块 | `plugins/<domain>/sections/` |
| `*Widget.qml` | `Item` | Bar 或面板可装配独立小部件 | `plugins/bar/widgets/<category>/` |
| `*Popup.qml` / `*Dialog.qml` | `PopupWindow` / `Item` | 浮层弹窗、对话框或右键菜单 | `plugins/**/` |

## 允许的重名白名单

以下 basename 在不同目录下承担刻意对称的多实现职责，允许共存，其余目录禁止新增无区分度的重名 `.qml` / `.js`：

- `Driver.qml`：`plugins/niri/Driver.qml` 与 `plugins/umbriel/Driver.qml`（多合成器驱动实现）。
- `IconButton.qml`、`StateLayer.qml`：`ui/legacy/` 与 `ui/m3/`（迁移期新旧并存，D5 清零后删除 `ui/legacy/`）。
- `WeatherCard.qml`：`plugins/bar/widgets/WeatherCard.qml` 与 `plugins/lock/cards/WeatherCard.qml`（两个独立表面的天气卡片）。

## 分层与导入约束

- `shell/commons/` 仅放无状态设计令牌、纯 JS 库（`commons/lib/`）与其薄 `pragma Singleton` 门面，禁止 `Timer` / `Process` / `FileView`。
- `shell/ui/` 通过 `containers/`（滚动/列表/菜单/弹窗）与 `effects/`（模糊/阴影/形状画布）分层，并由 `shell/ui/qmldir` 统一对外导出。
- 跨插件深层依赖优先走 `qs.commons` / `qs.services.<domain>` 模块命名空间，禁止新增 `../../../` 深层相对路径导入。
