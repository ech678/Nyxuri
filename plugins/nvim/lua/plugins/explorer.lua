-- 文件树侧边栏 (snacks.nvim explorer)
-- 快捷键: <leader>e (项目根目录) / <leader>E (cwd)
return {
  {
    "folke/snacks.nvim",
    opts = {
      explorer = {
        replace_netrw = true, -- 让 netrw 也用 snacks 的 explorer 打开
      },
    },
    keys = {
      {
        "<leader>e",
        function()
          Snacks.explorer({ cwd = LazyVim.root() })
        end,
        desc = "文件树 (项目根目录)",
      },
      {
        "<leader>E",
        function()
          Snacks.explorer()
        end,
        desc = "文件树 (当前目录)",
      },
      {
        "<leader>fe",
        function()
          Snacks.explorer({ cwd = LazyVim.root() })
        end,
        desc = "文件树 (项目根目录)",
      },
      {
        "<leader>fE",
        function()
          Snacks.explorer()
        end,
        desc = "文件树 (当前目录)",
      },
    },
  },
}
