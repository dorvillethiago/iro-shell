-- nvim --clean -l tests/nvim_palette.lua: checks Neovim's palette across all 22 curated themes
local repo = vim.fn.fnamemodify(arg[0], ":p:h:h")
package.path = repo .. "/nvim/.local/share/nvim/site/lua/?.lua;" .. package.path
local P = require("iro.palette")

local f = assert(io.open(repo .. "/theme/colors.json", "r"))
local catalog = vim.json.decode(f:read("*a"))
f:close()

local n, low, bad = 0, 99, 0
for id, t in pairs(catalog.themes) do
  local p = P.build(t)
  n = n + 1
  if p.light ~= (t.light == true) then
    bad = bad + 1; print(id, "light flag mismatch")
  end
  for _, key in ipairs({ "bg", "fg", "accent", "comment", "keyword", "func", "type", "string", "const", "red", "green", "yellow", "blue" }) do
    if type(p[key]) ~= "string" or not p[key]:match("^#%x%x%x%x%x%x$") then
      bad = bad + 1; print(id, key, "not a hex color:", p[key])
    end
  end
  local fg_c = P.contrast(p.fg, p.bg)
  local cm_c = P.contrast(p.comment, p.bg)
  low = math.min(low, fg_c)
  if fg_c < 5.0 then bad = bad + 1; print(id, "low fg contrast:", ("%.2f"):format(fg_c)) end
  if cm_c < 3.5 then bad = bad + 1; print(id, "low comment contrast:", ("%.2f"):format(cm_c)) end
  for _, role in ipairs(P.roles) do
    local c = P.contrast(p[role], p.bg)
    if c < 3.0 then bad = bad + 1; print(id, role, "low contrast:", ("%.2f"):format(c)) end
  end
end
if n ~= 22 then bad = bad + 1; print("expected 22 themes, got", n) end
print(("%d themes, lowest fg contrast %.1f, %d problems"):format(n, low, bad))
os.exit(bad == 0 and 0 or 1)
