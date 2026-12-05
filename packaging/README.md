# packaging — AUR 上架手册

单包全量 `nyxuri-git`：引擎 + `plugins/` + `shell/` 同船，`.system-install` 标记
驱动系统包模式（更新交给 pacman，引擎不越权 git pull）。`source` 拉取纯净
镜像仓 `ech678/Nyxuri-aur`（约 12 MiB，仅含 `main` 与 tags，避开主仓历史
`refs/pull/*` 残留）；由 `.github/workflows/mirror-sync.yml` 自动同步。

## 内容物

| 文件 | 职责 |
| --- | --- |
| `PKGBUILD` | 包配方。`depends` 只有引擎运行时（`python`）；每个插件的包都在 `optdepends`——`nyxuri on <plugin>` 披露并代装，pacman 不强塞桌面 |
| `gen-deps.py` | 依赖数组自动汇聚：加插件只动 `plugins/*/manifest.toml`，跑 `python3 packaging/gen-deps.py --update` 重写生成块。`ENGINE_OPTDEPENDS` 准入标准：仓库代码直接 spawn 它 |
| `nyxuri-git.install` | libalpm 提示钩子：升级只换 `/usr/share/nyxuri` 蓝图，永不自动重部署用户配置 |

## 发布流程（nyxuri-git 已上架；以下是元数据同步与复验流程）

**分工契约**：`packaging/` 是唯一真值源，AUR 仓库只收三件套（PKGBUILD、
.SRCINFO、nyxuri-git.install）。维护者 Yulliil；上游作者 Echoes678 暂无
AUR 账号（注册关闭，可在 aur-general 邮件列表申请手动建号；拿到账号后
由 Yulliil 加 co-maintainer，或 disown/adopt 接管）。

**触发规则**：GitHub push main **永不**需要动 AUR——`-git` 滚动包，
`source` 拉取镜像仓 `Nyxuri-aur` 的 `main`、`pkgver()` 构建时确定版本，
代码层零滞后（主仓推送由 `mirror-sync.yml` 自动同步到 `Nyxuri-aur`）。
只有元数据变了才需要同步 AUR：gen-deps 生成块（依赖数组）、`package()`
逻辑、install 钩子、source 地址。漂移自查（在 AUR 克隆内跑）：

```bash
diff <(curl -s https://raw.githubusercontent.com/ech678/Nyxuri/main/packaging/PKGBUILD) PKGBUILD
```

**维护交接卡**（同步元数据的机械操作，约 1 分钟；AUR 账号设置页挂 SSH
key，验证 `ssh aur@aur.archlinux.org` → `HI <user>!`）：

```bash
nyx=<Nyxuri 克隆路径> aur=<AUR 克隆路径>
cd "$nyx" && git pull --ff-only
cp packaging/PKGBUILD packaging/nyxuri-git.install "$aur/"
cd "$aur" && makepkg --printsrcinfo > .SRCINFO
git add -A && git commit -m "sync: packaging@$(git -C "$nyx" rev-parse --short HEAD)" && git push
```

**发布前复验**：`cd packaging && extra-x86_64-build`（devtools），随后
`namcap nyxuri-git-*.pkg.tar.zst` 对照下方假阳性清单，E 级应只剩已定性
条目；用户通道冒烟 `paru -S nyxuri-git && HOME=$(mktemp -d) /usr/bin/nyxuri test`。

**门面**：`README.md` / `README.zh-CN.md` Install 段 AUR 置顶（Git 仓库段
降级为「开发」），`humans-wiki/Home.md` / `Home-zh.md` 顶部 Install 块，
均已回填。

## namcap 已定性假阳性（勿"修复"）

| 报错 | 定性 |
| --- | --- |
| `glib2 detected and not included` | `gi.repository` 经 `python-gobject` 传递（noctalia 单元声明链覆盖）；namcap 不解析依赖树 |
| `python-typing_extensions detected` | vendor kdl 的 `if TYPE_CHECKING:` 块内兼容 fallback，运行时不触达（引擎要求 3.11+） |
| `QML module 'qs.plugins.*' is an uninstalled dependency` | quickshell root-relative import 语义，不是 QML 包 |
| `Dependency bash detected and implicitly satisfied` | bash 由 base 保证 |
