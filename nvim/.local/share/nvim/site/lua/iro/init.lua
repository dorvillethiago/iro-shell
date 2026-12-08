-- Colors from Iro Shell's theme (~/.cache/theme/theme.json), kept up to date while
-- Neovim is open. Installed by Iro; use it with `:colorscheme iro`.
local M = {}
local file = vim.fn.expand("~/.cache/theme/theme.json")
local override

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
  return { accent = t.accent, background = t.background }
end

function M.palette()
  local t = M.theme() or { accent = "#98bbe1", background = "#111111" }
  t.accent = override or t.accent
  return require("iro.palette").build(t)
end

function M.load()
  local p = M.palette()
  vim.cmd("highlight clear")
  vim.o.termguicolors = true
  vim.o.background = "dark"
  vim.g.colors_name = "iro"
  for name, spec in pairs(require("iro.groups")(p)) do
    vim.api.nvim_set_hl(0, name, type(spec) == "string" and { link = spec } or spec)
  end
  local term = { p.bg, p.red, p.green, p.yellow, p.blue, p.type, p.accent, p.fg }
  for i, color in ipairs(term) do
    vim.g["terminal_color_" .. i - 1] = color
    vim.g["terminal_color_" .. i + 7] = i == 1 and p.comment or color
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
  vim.api.nvim_create_user_command("IroAccent", function(o)
    if o.args ~= "" and not o.args:match("^#%x%x%x%x%x%x$") then
      return vim.notify("Use a color like #98bbe1, or nothing to go back", vim.log.levels.WARN)
    end
    override = o.args ~= "" and o.args or nil
    vim.cmd.colorscheme("iro")
  end, { nargs = "?", desc = "Try an accent in this window only" })
end

return M
