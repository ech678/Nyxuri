# Nyxuri Shell 性能与内存契约

> 本页是 Nyxuri Shell（纯 QML/JS 层）的性能、内存与延迟不变量契约，以 `shell/` 源码与 [test_perf_contracts.py](../../tests/shell/runtime/test_perf_contracts.py) 为准；阶段验收与容器基准见 [performance-plan](performance-plan.md)。

以下规则来自两波实战优化（提交 `9465b673`、`2375e5e9`），约 85%–90% 属 QML/SceneGraph 层，切换至 `qs-rs` 后仍直接生效。

## 1. 按需生命周期与回收

- **无消费者零实例、零定时器**：后台数据域通过 `ServiceRef` 租约或 `KeepWarm`（接入 `MemoryPressureService` 驱逐）按需存活；禁用 `visible: false` 冒充卸载，停用必须销毁对象并停止 Timer/Process/Socket（详见 [runtime-contracts](runtime-contracts.md)）。
- **多 Tab 与折叠组禁止急切构造**：`PreferenceCollapsibleGroup` 必须使用 `bodyComponent` 懒加载（不得内联子项树）；多标签设置页与重型弹层使用 `Loader { asynchronous: true }`，避免主线程首帧阻塞。
- **复用与防抖**：高频开关窗口（Settings / Clipboard / Launcher）经 `KeepWarm` 在 TTL 内保活，低内存时由 `MemoryPressureService` 立即释放。

## 2. 离屏 FBO 与阴影

- **禁止新增常驻字面量 `layer.enabled: true`**：离屏 FBO 只允许按可见、就绪（如 `status === Image.Ready`）或动画态动态门控，避免空闲表面常驻显存。
- **矩形阴影优先零 FBO `RectangularShadow`**：替代 `MultiEffect { shadowEnabled: true }` 时，**必须显式保留填充底板 `Rectangle`**——`RectangularShadow` 只绘阴影不绘底色（Spotlight 结果面板曾因此透明浮空）。

## 3. 图片与可变字体

- **解码尺寸有界且异步**：所有 `Image` 声明必须绑定与 DPR 对齐的 `sourceSize` 并显式声明 `asynchronous`（锁屏防闪截帧等例外需写明 `asynchronous: false` 与原因）。
- **大图外置缩略图**：壁纸等高分辨率资源经 `WallpaperThumbnailService` + `shell/scripts/system/wallpaper-thumbs.py` 生成缩略图；主壁纸视口保持 `cache: false` 避免双份解码缓存驻留。
- **可变字体轴量化**：`MaterialSymbol` 的 `fill` / `grade` 等可变轴须按步长量化（如 `0.5`），防止连续插值导致字体字形缓存爆炸。

## 4. 核心原语瘦身与防风暴

- **原子控件零常驻开销**：`StyledText`、`MaterialSymbol`、`StateLayer`、`Surface`、`Button` 等高频原语不得常驻空闲动画、阴影或焦点环；按需走 `Loader`。
- **批量合并与瞬态抑制**：切换明暗/主题时通过 `M3Motion.colorAnimationsSuppressed` 瞬态抑制百级表面同步补间；`I18nService`、`SpotlightCatalog`、`ConfigService` 热路径做批处理/缓存，禁止每次交互重建整棵 Schema 默认树。
- **编译期作用域绑定**：新建或修改热点列表/弹层文件时优先添加 `pragma ComponentBehavior: Bound`，避免动态上下文查找开销。

## 5. 运行时底座边界（切换 `qs-rs` 时复测）

- `shell/nyxuri-shell` 中的 `MALLOC_CONF`、`QS_DISABLE_CRASH_HANDLER` 等宿主环境变量与绝对 RSS/帧时间预算不属于纯 QML 契约，切换至 `qs-rs` 后须在隔离容器重新标定。
- 不在本页硬编码未经当前容器镜像复测的绝对内存/帧时间阈值；也不以全局关闭动画、模糊或功能来换取数字。

## 自动防反弹验收

静态棘轮由 [test_perf_contracts.py](../../tests/shell/runtime/test_perf_contracts.py) 与 [test_entropy_ratchets.py](../../tests/shell/arch/test_entropy_ratchets.py) 执行，并已接入 `tests/check.py` 的 `_SHELL_FAST_TESTS`（`layer.enabled: true` 只降不升、`Image` 缺 `sourceSize`/`asynchronous` 清零、折叠组缺失 `bodyComponent` 清零、异步 `Loader` 与 `ComponentBehavior: Bound` 只升不降）：

```bash
python3 -m unittest tests/shell/runtime/test_perf_contracts.py tests/shell/arch/test_entropy_ratchets.py -q
```
