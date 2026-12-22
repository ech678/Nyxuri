# Noctalia 主题适配

本目录是 Nyxuri 主题管线的物理归属：主题调度配置、视频壁纸 hook 与 GTK Material You 模板。
现行实现细节以源码与 [theme-pipeline](../../llms-wiki/shell/theme-pipeline.md) 为准。

## 组件

```
plugins/noctalia/
├── noctalia-config.toml   ← hook + user template 注册
├── wallpaper-hook.sh      ← 壁纸切换 hook（视频缩略图）
├── mpvpaper-sync.sh       ← mpvpaper 视频壁纸同步
└── tools/                 ← orbit 系列与壁纸选择器
```

GTK 模板位于 `plugins/theme/gtk-3.0.css` 与 `plugins/theme/gtk-4.0.css`，由主题模板渲染管线输出；
应用主题模板位于 `plugins/theme/`，深浅系统写手统一归 `nyxuri/system/theme.py`（`nyxuri theme`）。

## 信号路径

| 路径 | 机制 | 使用方 |
| --- | --- | --- |
| Portal `color-scheme` | gsettings → xdg-desktop-portal → AdwStyleManager | GTK4/libadwaita 应用 |
| `settings.ini` `prefer-dark-theme` | `nyxuri theme` 写入 | Chromium 系应用 |
| `gtk-theme-name` | `adw-gtk3(-dark)` | GTK3 应用 |

GTK4 的 M3 配色通过 `@media (prefers-color-scheme)` 实时切换；GTK3 使用 `@define-color` 分层热重载。

## 技术约束

- Noctalia 调色板的 `foreground` token 不可用，GTK 模板必须使用 `on_background` 派生前景色。
- 模板渲染不使用 CSS filter；透明/混合效果以 `color-mix` 与双行 fallback 实现。
- `noctalia-config.toml` 只注册 hook 与 user template；系统写手不在此目录重复实现。

## 相关文件

| 文件 | 职责 |
| --- | --- |
| `nyxuri/system/theme.py` | 深浅切换系统写手（唯一） |
| `nyxuri/cli.py` | `nyxuri theme` 子命令 |
| `plugins/theme/` | GTK/M3 主题模板与调色板输出 |
| `plugins/noctalia/tools/` | orbit 与 wallpaper picker |

历史移植/排查记录查 Git 历史；本节只保留仍影响当前实现的约束。
