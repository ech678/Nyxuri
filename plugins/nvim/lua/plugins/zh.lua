-- 中文化配置：which-key 分组、lualine 模式名、启动页按钮
-- 注意：Neovim 本身（消息/错误/帮助文档）没有官方中文，这里只改配置层文案。
return {
  -- 1) which-key 分组提示改中文
  {
    "folke/which-key.nvim",
    opts = {
      spec = {
        { "<leader><tab>", group = "标签页" },
        {
          "<leader>b",
          group = "缓冲区",
          expand = function()
            return require("which-key.extras").expand.buf()
          end,
        },
        { "<leader>c", group = "代码" },
        { "<leader>cx", group = "提取" },
        { "<leader>d", group = "调试" },
        { "<leader>dp", group = "性能分析" },
        { "<leader>f", group = "文件/查找" },
        { "<leader>g", group = "Git" },
        { "<leader>gh", group = "Git 区段" },
        { "<leader>o", group = "Overseer" },
        { "<leader>q", group = "退出/会话" },
        { "<leader>s", group = "搜索" },
        { "<leader>t", group = "测试" },
        { "<leader>u", group = "界面" },
        {
          "<leader>w",
          group = "窗口",
          proxy = "<c-w>",
          expand = function()
            return require("which-key.extras").expand.win()
          end,
        },
        { "<leader>x", group = "诊断/快速修复" },
        { "[", group = "上一个" },
        { "]", group = "下一个" },
        { "g", group = "跳转" },
        { "gs", group = "环绕" },
        { "z", group = "折叠" },

        -- 覆盖 which-key 自带 presets 的默认键位说明（视觉模式弹窗）
        { "!", desc = "运行程序", mode = { "n", "x" } },
        { "<", desc = "向左缩进", mode = { "n", "x" } },
        { ">", desc = "向右缩进", mode = { "n", "x" } },
        { "V", desc = "行可视", mode = { "n", "x" } },
        { "c", desc = "修改", mode = { "n", "x" } },
        { "d", desc = "删除", mode = { "n", "x" } },
        { "gU", desc = "转大写", mode = { "n", "x" } },
        { "gu", desc = "转小写", mode = { "n", "x" } },
        { "g~", desc = "切换大小写", mode = { "n", "x" } },
        { "gw", desc = "格式化", mode = { "n", "x" } },
        { "r", desc = "替换", mode = { "n", "x" } },
        { "v", desc = "可视", mode = { "n", "x" } },
        { "y", desc = "复制", mode = { "n", "x" } },
        { "zf", desc = "创建折叠", mode = { "n", "x" } },
        { "~", desc = "切换大小写", mode = { "n", "x" } },
        { "$", desc = "行尾", mode = { "o", "x", "n" } },
        { "%", desc = "匹配括号", mode = { "o", "x", "n" } },
        { "0", desc = "行首", mode = { "o", "x", "n" } },
        { "F", desc = "跳转到上一个字符", mode = { "o", "x", "n" } },
        { "G", desc = "最后一行", mode = { "o", "x", "n" } },
        { "T", desc = "跳转到上一个字符前", mode = { "o", "x", "n" } },
        { "^", desc = "行首（非空白）", mode = { "o", "x", "n" } },
        { "b", desc = "上一个词", mode = { "o", "x", "n" } },
        { "e", desc = "下一个词尾", mode = { "o", "x", "n" } },
        { "f", desc = "跳转到下一个字符", mode = { "o", "x", "n" } },
        { "ge", desc = "上一个词尾", mode = { "o", "x", "n" } },
        { "gg", desc = "第一行", mode = { "o", "x", "n" } },
        { "h", desc = "左", mode = { "o", "x", "n" } },
        { "j", desc = "下", mode = { "o", "x", "n" } },
        { "k", desc = "上", mode = { "o", "x", "n" } },
        { "l", desc = "右", mode = { "o", "x", "n" } },
        { "t", desc = "跳转到下一个字符前", mode = { "o", "x", "n" } },
        { "w", desc = "下一个词", mode = { "o", "x", "n" } },
        { "{", desc = "上一个空行", mode = { "o", "x", "n" } },
        { "}", desc = "下一个空行", mode = { "o", "x", "n" } },
        { ";", desc = "下一个 f/t/F/T", mode = { "o", "x", "n" } },
        { ",", desc = "上一个 f/t/F/T", mode = { "o", "x", "n" } },
        { "/", desc = "向前搜索", mode = { "o", "x", "n" } },
        { "?", desc = "向后搜索", mode = { "o", "x", "n" } },
        { "B", desc = "上一个大写词", mode = { "o", "x", "n" } },
        { "E", desc = "下一个大写词尾", mode = { "o", "x", "n" } },
        { "W", desc = "下一个大写词", mode = { "o", "x", "n" } },
        { "s", desc = "快速跳转", mode = { "n", "x", "o" } },
        { "S", desc = "语法树跳转", mode = { "n", "x", "o" } },
        { "R", desc = "语法树搜索", mode = { "o", "x" } },
        { "n", desc = "下一个搜索结果", mode = { "n", "x", "o" } },
        { "N", desc = "上一个搜索结果", mode = { "n", "x", "o" } },
        -- 撤销/重做：Neovim 内置命令，本身没有映射，补上提示
        { "u", desc = "撤销", mode = { "n" } },
        { "<C-r>", desc = "重做", mode = { "n" } },
        { "<C-S-z>", desc = "撤销", mode = { "n", "i" } },
        { "<C-u>", desc = "重做", mode = { "n" } },
        { "U", desc = "撤销整行修改", mode = { "n" } },
        { "g-", desc = "更早的修改状态", mode = { "n" } },
        { "g+", desc = "更晚的修改状态", mode = { "n" } },
        -- 可视模式下 u/U 是大小写转换操作符
        { "u", desc = "转小写", mode = { "x" } },
        { "U", desc = "转大写", mode = { "x" } },
      },
    },
  },

  -- 2) 视觉模式（按 v 之后）弹出的小窗文本对象说明改中文
  --    替换 LazyVim.mini.ai_whichkey（英文写死在 lazyvim/util/mini.lua）
  {
    "nvim-mini/mini.ai",
    init = function()
      local mini = require("lazyvim.util.mini")
      mini.ai_whichkey = function(opts)
        local objects = {
          { " ", desc = "空白" },
          { '"', desc = "双引号字符串" },
          { "'", desc = "单引号字符串" },
          { "(", desc = "() 括号块" },
          { ")", desc = "() 括号块（含空白）" },
          { "<", desc = "<> 尖括号块" },
          { ">", desc = "<> 尖括号块（含空白）" },
          { "?", desc = "用户输入提示" },
          { "U", desc = "函数调用（不含点号）" },
          { "[", desc = "[] 方括号块" },
          { "]", desc = "[] 方括号块（含空白）" },
          { "_", desc = "下划线变量" },
          { "`", desc = "反引号字符串" },
          { "a", desc = "参数" },
          { "b", desc = ")]} 配对块" },
          { "c", desc = "类" },
          { "d", desc = "数字" },
          { "e", desc = "驼峰/蛇形命名" },
          { "f", desc = "函数" },
          { "g", desc = "整个文件" },
          { "i", desc = "缩进块" },
          { "o", desc = "代码块/条件/循环" },
          { "q", desc = "引号内容" },
          { "t", desc = "标签" },
          { "u", desc = "函数调用" },
          { "{", desc = "{} 花括号块" },
          { "}", desc = "{} 花括号块（含空白）" },
        }

        local group_names = {
          around = "环绕",
          inside = "内部",
          next = "下一个",
          last = "上一个",
        }

        ---@type wk.Spec[]
        local ret = { mode = { "o", "x" } }
        ---@type table<string, string>
        local mappings = vim.tbl_extend("force", {}, {
          around = "a",
          inside = "i",
          around_next = "an",
          inside_next = "in",
          around_last = "al",
          inside_last = "il",
        }, opts.mappings or {})
        mappings.goto_left = nil
        mappings.goto_right = nil

        for name, prefix in pairs(mappings) do
          name = name:gsub("^around_", ""):gsub("^inside_", "")
          ret[#ret + 1] = { prefix, group = group_names[name] or name }
          for _, obj in ipairs(objects) do
            local desc = obj.desc
            if prefix:sub(1, 1) == "i" then
              desc = desc:gsub("（含空白）", "")
            end
            ret[#ret + 1] = { prefix .. obj[1], desc = desc }
          end
        end
        require("which-key").add(ret, { notify = false })
      end
    end,
  },

  -- 3) 状态栏左下角的模式名改中文（普通/插入/可视/替换/命令）
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      local modes = {
        ["n"] = "普通",
        ["i"] = "插入",
        ["v"] = "可视",
        ["V"] = "行可视",
        ["\22"] = "块可视",
        ["c"] = "命令",
        ["R"] = "替换",
        ["r"] = "替换",
        ["s"] = "选择",
        ["S"] = "行选择",
        ["t"] = "终端",
        ["!"] = "Shell",
        ["no"] = "普通",
      }
      opts.sections = opts.sections or {}
      opts.sections.lualine_a = {
        function()
          local m = vim.api.nvim_get_mode().mode
          return modes[m] or m:upper()
        end,
      }
    end,
  },

  -- 4) 启动页按钮改中文
  {
    "snacks.nvim",
    opts = {
      dashboard = {
        preset = {
          keys = {
            { icon = " ", key = "f", desc = "查找文件", action = ":lua Snacks.dashboard.pick('files')" },
            { icon = " ", key = "n", desc = "新建文件", action = ":ene | startinsert" },
            { icon = " ", key = "g", desc = "全文搜索", action = ":lua Snacks.dashboard.pick('live_grep')" },
            { icon = " ", key = "r", desc = "最近文件", action = ":lua Snacks.dashboard.pick('oldfiles')" },
            { icon = " ", key = "c", desc = "编辑配置", action = ":lua Snacks.dashboard.pick('files', {cwd = vim.fn.stdpath('config')})" },
            { icon = " ", key = "s", desc = "恢复会话", section = "session" },
            { icon = " ", key = "x", desc = "Lazy 扩展", action = ":LazyExtras" },
            { icon = " ", key = "l", desc = "插件管理", action = ":Lazy" },
            { icon = " ", key = "q", desc = "退出", action = ":qa" },
          },
        },
      },
    },
  },
}
