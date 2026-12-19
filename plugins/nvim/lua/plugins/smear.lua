return {
  {
    "sphamba/smear-cursor.nvim",
    opts = {
      -- 1. 核心物理引擎调教：制造“橡皮筋”般的极限拉扯感
      stiffness = 0.5, -- 降低头部刚度，让光标主体移动产生延迟拉伸
      trailing_stiffness = 0.15, -- 极度降低尾部刚度，让尾巴拖拽得非常长
      damping = 0.65, -- 核心参数：降低阻尼！让拖尾在到达终点时产生明显的“果冻回弹”
      stiffness_insert_mode = 0.5, -- 插入模式下的拉伸刚度
      trailing_stiffness_insert_mode = 0.4, -- 插入模式下的拖尾刚度
      damping_insert_mode = 0.8, -- 插入模式下的阻尼

      -- 2. 渲染管线优化：提高帧率与平滑度
      time_interval = 10, -- 将渲染间隔从默认的 17ms 压缩到 10ms，提升丝滑度
      distance_stop_animating = 0.1, -- 距离目标多近时停止动画

      -- 3. 开启隐藏的粒子喷射系统（FIRE HAZARD 模式）
      particles_enabled = true, -- 激活粒子引擎
      particle_spread = 1.5, -- 粒子喷射的扩散角度
      particles_per_second = 150, -- 每秒喷射的粒子数量（太高会导致终端卡顿）
      particle_max_lifetime = 600, -- 粒子在屏幕上的存活时间（毫秒）
      particle_max_initial_velocity = 15, -- 粒子飞溅的初速度
      particle_damping = 0.2, -- 粒子的空气阻力
      particle_gravity = -30, -- 粒子的重力（负数代表向上漂浮，正数向下坠落）
      min_distance_emit_particles = 2, -- 移动超过多少个字符距离才开始喷射粒子

      -- 4. 视觉渲染与 Tokyo Night 融合
      smear_between_buffers = true, -- 切换文件时保留跨屏拖尾
      smear_between_neighbor_lines = true, -- 上下行移动时保留拖尾
      scroll_buffer_space = true, -- 滚动屏幕时产生空间拖拽感

      -- 颜色匹配：强制使用 Tokyo Night 的亮蓝色作为拖尾和粒子颜色
      -- 如果你的终端光标颜色不同，可以修改这个 Hex 值
      cursor_color = "#7aa2f7",

      -- 消除终端透明背景下的黑色阴影（如果你使用的是普通字体而非 Cascadia Code）
      legacy_computing_symbols_support = false,
      transparent_bg_fallback_color = "#1a1b26", -- Tokyo Night 的底层背景色，用于消除拖尾周围的黑色方块阴影
    },
  },
}
