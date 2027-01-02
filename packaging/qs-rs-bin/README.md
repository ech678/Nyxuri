# packaging/qs-rs-bin — AUR 上架与追版手册

> 已上架 AUR：[`qs-rs-bin`](https://aur.archlinux.org/packages/qs-rs-bin)（`Provides: qs-rs`，维护者 Yulliil）。

预编译 [snowarch/qs-rs](https://github.com/snowarch/qs-rs)（自带 Qt 6.12.1、`layer-shell-qt`、`Kirigami`、`KSyntaxHighlighting`、`Qt5Compat` 等，不含可选的 `webengine` 包）。最终安装包约 56 MiB，解包后约 192 MiB。

## 设计要点

- **与原版 `quickshell` 共存**：安装到 `/opt/qs-rs/`，入口为 `/usr/bin/qs-rs`（两行 `exec` wrapper，保证 `bin/qt.conf` 与 `$ORIGIN` RPATH 稳定），`provides=('qs-rs')` / `conflicts=('qs-rs')`，不占用 `/usr/bin/qs` 也不冲突 `quickshell`。
- **零编译、防干扰**：直接拉官方 `x86_64` Release tarball（独立 `SRCDEST` 文件名防共享缓存撞名），`options=('!strip' '!debug')` 保护已 `patchelf` 的 bundled Qt `.so`。
- **防御式 `package()`**：先校验 `bin/qs`、`bin/qt.conf`、`lib/`、`plugins/`、`qml/` 完整性再安装，上游改目录结构时立刻中止而非产出残包。
- **版权与来源**：原样安装官方 `SOURCES` 与 `share/licenses/`（含 Qt SBOM、KDE、jemalloc、libgomp）至 `/usr/share/licenses/qs-rs-bin/`。
- **依赖数组**：由包内全部 136 个 ELF 的 `readelf -d` 直连 `DT_NEEDED` 与 `pacman -Qo` 实测反推（零 `not found`），仅 `mesa` 为 `dlopen` 的 EGL/DRI 驱动。

## 文件分工

| 文件 | 职责 |
| --- | --- |
| `PKGBUILD` | AUR 包配方唯一真值源（维护者 Yulliil，贡献者 Echoes Amairo） |
| `bump.sh` | 一键追版脚本：查最新 GitHub Release、校验官方 `.sha256` 与 tarball 可达性、原子更新 `PKGBUILD`（支持 `--dry-run` 与 `--aur-dir`） |

## 维护交接卡（Yulliil）

### 1. 首次创建 AUR 仓库

AUR 只收 `PKGBUILD` 与 `.SRCINFO`：

```bash
git clone ssh://aur@aur.archlinux.org/qs-rs-bin.git
cp packaging/qs-rs-bin/PKGBUILD qs-rs-bin/
cd qs-rs-bin
makepkg --printsrcinfo > .SRCINFO
git add PKGBUILD .SRCINFO
git commit -m "Initial import: qs-rs-bin 0.1.25-1"
git push
```

### 2. 日常追版（上游发新版后）

```bash
# 先干跑确认版本号与 SHA-256
packaging/qs-rs-bin/bump.sh --dry-run

# 更新本仓 PKGBUILD，并同步到 AUR 克隆（自动刷新 .SRCINFO，不会自动 commit/push）
packaging/qs-rs-bin/bump.sh --aur-dir /path/to/aur/qs-rs-bin

# 纯净 chroot 构建 + namcap 复验后推送
cd /path/to/aur/qs-rs-bin && extra-x86_64-build && namcap qs-rs-bin-*.pkg.tar.zst
git add PKGBUILD .SRCINFO && git commit -m "upgpkg: qs-rs-bin <ver>-1" && git push
```

### 3. 本地安装试用

```bash
cd packaging/qs-rs-bin && makepkg -si
qs-rs --version
```

## `namcap` 已定性假阳性（v0.1.25 实测，勿"修复"）

| 报错 | 定性 |
| --- | --- |
| `E: ELF files outside of a valid path ('opt/')` | 官方自包含 Qt bundle 故意装在 `/opt/qs-rs/`，避免污染系统 Qt |
| `E: Dependency kirigami / qt6-5compat / qt6-declarative / qt6-multimedia detected and not included` | 这四个 QML 模块已随 bundle 内置在 `/opt/qs-rs/qml/` 与 `lib/`，不应再装系统包 |
| `W: Referenced library 'libbz2.so.1' is an uninstalled dependency` / `may not be needed ('bzip2')` | `/usr/lib/libbz2.so.1` 是 `bzip2` 包提供的真实软链（`namcap` 未识别其 `provides`） |
| `W: Dependency included, but may not be needed ('mesa')` | Wayland EGL/DRI 驱动由运行时 `dlopen` 加载（上游 `SOURCES` 明确列出 `mesa` 来自系统） |
| `W: Dependency bash detected and implicitly satisfied` | `/usr/bin/qs-rs` 为 POSIX `#!/bin/sh` wrapper，由 `base` 保证 |
| `W: ... lacks FULL RELRO / unstripped / RPATH / non-PIE / FORTIFY / Unused shared library / no-sym` | 上游官方预编译二进制及 Qt/KDE 动态库既有构建特征；`-bin` 包禁止重新 strip |
| `PKGBUILD W: Reference to x86_64 should be changed to $CARCH` | `makepkg` 语法要求架构专属数组名为 `source_x86_64` / `sha256sums_x86_64` |

## 实测基线（v0.1.25）

- `qs-rs --version`：`Quickshell 0.3.2 (revision ce6f7442bd01d5700ce26ad2b8eb2a1727b24270, distributed by qs-rs 0.1.25)`
- 离线检查 `qs-rs -p shell check`（未改 Shell 兼容层前）：558 个文件中 12 个报错——真实 Shell 报错 10 条全部源于 `parentWindow`（`services/FilePickerWindow.qml:77` 与 `plugins/wallpaper/components/WallpaperColorPicker.qml:52` 及上游引用链），其余 2 条在 `scripts/dev/`（`probe-bar.qml` 与 `m3e_settings_showcase.qml`）。
