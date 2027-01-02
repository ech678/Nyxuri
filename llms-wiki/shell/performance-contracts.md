# Nyxuri Shell 性能与内存契约

> 本页是 Nyxuri Shell（纯 QML/JS 层）的性能、内存与延迟不变量契约，以 `shell/` 源码与 [test_perf_contracts.py](../../tests/shell/runtime/test_perf_contracts.py) 为准；阶段验收与容器基准见 [performance-plan](performance-plan.md)。

以下规则来自实战优化（`9465b673`、`2375e5e9`）与后续长效加固，约 85%–90% 属 QML/SceneGraph 层，切换至 `qs-rs` 后仍直接生效。

## 1. 按需生命周期与回收

- **无消费者零实例、零定时器**：后台数据域通过 `ServiceRef` 租约或 `KeepWarm` 按需存活；`KeepWarm` 仅在关闭后的 TTL 保活期内向 `MemoryPressureService` 持有 `acquirePressure()`，桌面空闲且无热留存表面时 `pressureTimer` 保持停表。禁用 `visible: false` 冒充卸载，停用必须销毁对象并停止 Timer/Process/Socket（详见 [runtime-contracts](runtime-contracts.md)）。
- **多 Tab 与折叠组禁止急切构造**：`PreferenceCollapsibleGroup` 必须使用 `bodyComponent` 懒加载（不得内联子项树）；多标签设置页与重型弹层使用 `Loader { asynchronous: true }`，避免主线程首帧阻塞。
- **复用、防抖与单一计时源**：高频开关窗口（Settings / Clipboard / Launcher）统一由单一 `KeepWarm` 管理 TTL 回收（禁止与手写 `idleUnloadTimer` 双轨重叠），低内存时通过 `Qt.callLater(dropNow)` 立即释放（禁 `interval: cond ? 0 : ...` 变相零间隔）；`SettingsPageHost` 预热组件须有上限并随 `flushCache()` / 错误状态显式 `.destroy()`。

## 2. 离屏 FBO 与阴影

- **零 `Qt5Compat` 与零常驻字面量 `layer.enabled: true`**：全仓已彻底清零 `import Qt5Compat`（0）与字面量 `layer.enabled: true`（0）；全仓非 `false` 动态门控绑定 ≤ 66。
- **单 FBO SDF 圆角裁剪与零 FBO 边框镂空**：圆角视口/头像/缩略图统一使用纯 Qt 6 `RoundedMaskEffect`（[rounded_mask.frag](../../shell/ui/effects/shaders/frag/rounded_mask.frag)，砍掉 `maskSource` 第二块 FBO）；全屏framed 边框使用 `FrameCutoutEffect`（[frame_cutout.frag](../../shell/ui/effects/shaders/frag/frame_cutout.frag)，0 离屏 FBO）。
- **矩形阴影优先零 FBO `RectangularShadow`**：替代 `MultiEffect { shadowEnabled: true }` 时，**必须显式保留填充底板 `Rectangle`**——`RectangularShadow` 只绘阴影不绘底色。
- **Canvas 默认走 CPU `Canvas.Image`**：产品 `Canvas` 总数 ≤ 10 且 100% 显式声明 `renderTarget: Canvas.Image`（0 GPU FBO Canvas；纯弧环等优先用 Qt 6 `Shape.CurveRenderer`）。

## 3. 图片与可变字体

- **解码尺寸有界且异步**：所有 `Image` 必须绑定与 DPR 对齐的 `sourceSize` 并显式声明 `asynchronous`（锁屏防闪截帧等例外需写明原因）；所有 `IconImage` 必须声明 `implicitSize` 或 `sourceSize`。
- **大图外置缩略图**：壁纸等高分辨率资源经 `WallpaperThumbnailService` + `shell/scripts/system/wallpaper-thumbs.py` 生成缩略图；主壁纸视口保持 `cache: false` 避免双份解码缓存驻留。
- **可变字体轴量化**：`MaterialSymbol` 的 `fill` / `grade` 等可变轴须按步长量化（如 `0.5`），防止连续插值导致字体字形缓存爆炸。

## 4. 核心原语瘦身、启动去阻塞与防风暴

- **原子控件零常驻子节点与帧级合并**：`StyledText` / `MaterialSymbol` 取消常驻空闲 `Loader`（改按需 `createObject` + `.destroy()`）；`StateLayer` / `Surface` 首帧就绪统一经 `M3Motion.deferReady(root)` 帧级合并调度，避免开窗百级 `Qt.callLater` 闭包风暴。
- **非核心单例延迟探测**：`BluetoothPairingAgent`、`RecordingService`、`AudioRecordingService` 取消 `Component.onCompleted` 急切探测（按需 `ensureProbed()`/`start()`）；`ClipboardService`、`ApplicationService`、`TemplateService`、`WallpaperService` 的启动期扫盘/探针统一排入 `ShellStartupService.scheduleBackground(...)`。
- **批量合并与瞬态抑制**：切换明暗/主题时通过 `M3Motion.colorAnimationsSuppressed` 瞬态抑制百级表面同步补间；`I18nService`、`SpotlightCatalog`、`ConfigService` 热路径做批处理/缓存，禁止每次交互重建整棵 Schema 默认树。
- **编译期作用域绑定**：`shell/ui/m3/`、`shell/ui/`、`shell/commons/`、`shell/services/` 及 `launcher`/`clipboard`/`dock`/`wallpaper` 已全量启用 `pragma ComponentBehavior: Bound`（全仓下限 ≥ 308），新建或修改热点列表/弹层文件时优先添加。

## 5. 启动缓存与运行时底座边界

- **`nyxuri-shell` 缓存指纹**：默认使用 `find -printf '%P\0%s\0%T@\0'` + `stat` 快速元数据指纹（回收 ~80ms 启动开销）；需要字节级严格校验时设 `NYXURI_CACHE_STRICT_HASH=1`。
- `MALLOC_CONF`、`QS_DISABLE_CRASH_HANDLER` 等宿主环境变量与绝对 RSS/帧时间预算不属于纯 QML 契约，切换至 `qs-rs` 后须重新标定；不以全局关闭动画、模糊或功能来换取数字。

## 6. 自动防反弹与实机对比闭环

- **静态棘轮与生命周期审计**：由 [test_perf_contracts.py](../../tests/shell/runtime/test_perf_contracts.py)、[test_entropy_ratchets.py](../../tests/shell/arch/test_entropy_ratchets.py) 与 [audit-lifecycle.py](../../shell/scripts/dev/audit-lifecycle.py)（含 `LIFE007` 三元零间隔拦截与 `LIFE009` 动态 `Qt.createComponent` 清理检查）执行，并接入 `tests/check.py` 与 PR CI。
- **离线编译门禁**：`test_qs_rs_offline_qml_check` 在存在 `qs-rs` 时自动跑 `qs-rs -p shell check`（纯离线静态编译，过滤 `scripts/dev/` 非产品夹具后断言 0 errors）；[lint-qml.sh](../../shell/scripts/dev/lint-qml.sh) 在缺 `qmllint` 时自动回退至此。
- **只读实机前后对比**：改动大组件或性能路径前后，由开发者在已运行桌面会话执行 [perf-snapshot.py](../../shell/scripts/dev/perf-snapshot.py)（采 `/proc/<pid>` PSS/memfd、`qs-rs memory [reclaim]`、`qs-rs errors` 与 `shell metrics`）：

```bash
python3 -m unittest tests/shell/runtime/test_perf_contracts.py tests/shell/arch/test_entropy_ratchets.py tests/shell/arch/test_lifecycle_audit.py -q
python3 shell/scripts/dev/perf-snapshot.py --output /tmp/nyxuri-perf-before.json
python3 shell/scripts/dev/perf-snapshot.py --reclaim --compare /tmp/nyxuri-perf-before.json
```
