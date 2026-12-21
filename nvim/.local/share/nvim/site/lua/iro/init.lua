-- Colors from Iro Shell's theme (~/.cache/theme/theme.json), kept up to date while
-- Neovim is open. Installed by Iro; use it with `:colorscheme iro`.
local M = {}
local file = vim.fn.expand("~/.cache/theme/theme.json")

function M.theme()
  local f = io.open(file)
  if not f then
    return nil
  end
  local ok, t = pcall(vim.json.decode, f:read("*a"))
  f:close()
  if not ok or type(t) ~= "table" then
    return nil
  end
  for _, key in ipairs({ "accent", "background" }) do
    if type(t[key]) ~= "string" or not t[key]:match("^#%x%x%x%x%x%x$") then
      return nil
    end
  end
  return t
end

function M.palette()
  local t = M.theme() or { accent = "#7aa2f7", background = "#1a1b26" }
  return require("iro.palette").build(t)
end

function M.load()
  local p = M.palette()
  vim.cmd("highlight clear")
  vim.o.termguicolors = true
  vim.o.background = p.light and "light" or "dark"
  vim.g.colors_name = "iro"
  for name, spec in pairs(require("iro.groups")(p)) do
    vim.api.nvim_set_hl(0, name, type(spec) == "string" and { link = spec } or spec)
  end
  for i = 1, 8 do
    vim.g["terminal_color_" .. i - 1] = p.ansi_normal[i]
    vim.g["terminal_color_" .. i + 7] = p.ansi_bright[i]
  end
  M.watch()
end

local watcher, last
-- Recolors when the desktop's theme changes, while "iro" is the color scheme
function M.watch()
  if watcher then
    return
  end
  local timer = vim.uv.new_timer()
  watcher = vim.uv.new_fs_event()
  last = vim.inspect(M.theme())
  -- The folder, not the file: it is replaced on every change
  watcher:start(vim.fs.dirname(file), {}, function(_, name)
    if name and name ~= "theme.json" then
      return
    end
    timer:start(80, 0, vim.schedule_wrap(function()
      local t = M.theme()
      if t and vim.inspect(t) ~= last and vim.g.colors_name == "iro" then
        last = vim.inspect(t)
        vim.cmd.colorscheme("iro")
      end
    end))
  end)
end

return M
