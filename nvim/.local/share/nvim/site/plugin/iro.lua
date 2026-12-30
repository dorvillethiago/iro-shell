-- Iro's colors when nothing else chose a color scheme, also with lazy.nvim.
-- A config that picks one wins, and so does LazyVim, which picks its own.
if vim.g.colors_name or vim.fn.has("nvim-0.10") == 0 or not require("iro").theme() then
  return
end
vim.cmd.colorscheme("iro")
