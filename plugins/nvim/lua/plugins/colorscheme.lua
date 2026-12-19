return {
  {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    opts = {
      style = "night", -- 与 Starship 的 tokyo-night 预设保持同源
      transparent = true, -- 开启全局透明
      
      -- 针对 Neovim 0.11+ 的 Bufferline 不透明 Bug 的物理修复
      on_colors = function(colors)
        colors.bg = "NONE"
        colors.bg_dark = "NONE"
        colors.bg_float = "NONE"
      end,
      
      styles = {
        sidebars = "transparent",
        floats = "transparent",
      },
    },
  },
}
