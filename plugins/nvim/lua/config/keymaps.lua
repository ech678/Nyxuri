-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- 撤销/重做：按你的要求改成 Ctrl+Shift+Z = 撤销，Ctrl+U = 重做
-- 注意：Ctrl+U 在普通模式原本是"上翻半页"，现在被重做占用；想保留翻页可改 <C-y>
vim.keymap.set("n", "<C-S-z>", function()
  vim.cmd("undo")
end, { desc = "撤销" })

vim.keymap.set("n", "<C-u>", function()
  vim.cmd("redo")
end, { desc = "重做" })

-- 插入模式：Ctrl+Shift+Z 也能撤销（先回普通模式再撤销，避免打断输入法/合成）
vim.keymap.set("i", "<C-S-z>", "<Esc>u", { desc = "撤销" })
