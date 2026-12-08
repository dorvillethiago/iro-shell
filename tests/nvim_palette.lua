-- nvim --clean -l tests/nvim_palette.lua: Neovim's colors for hundreds of accents on every base
package.path = vim.fn.fnamemodify(arg[0], ":p:h:h") .. "/nvim/.local/share/nvim/site/lua/?.lua;" .. package.path
local P = require("iro.palette")
local n, worst, low, bad = 0, 9, 99, 0
local function check(accent, bg)
  local p = P.build({ accent = accent, background = bg })
  n = n + 1
  local _, ga, gb = P.lab(accent)
  if math.sqrt(ga * ga + gb * gb) < 0.005 then
    for _, role in ipairs(P.roles) do
      if p[role]:sub(2, 3) ~= p[role]:sub(4, 5) or p[role]:sub(2, 3) ~= p[role]:sub(6, 7) then
        bad = bad + 1; print(accent, role, p[role], "gray accent got a hue")
      end
    end
  end
  local glass = P.mix(bg, "#ffffff", 0.12)
  if P.contrast(p.comment, glass) < 2.95 or P.contrast(p.number, glass) < 1.85 then
    bad = bad + 1; print(accent, bg, "dim text is lost on glass")
  end
  local names = vim.list_extend({ "fg", "comment" }, P.roles)
  for i, a in ipairs(names) do
    local c = P.contrast(p[a], bg)
    local floor = a == "comment" and 4 or (p.mono and 4.5 or 6)
    local fails = c < floor
    if a ~= "comment" then low = math.min(low, c) end
    for j = i + 1, #names do
      local d = P.distance(p[a], p[names[j]])
      worst = math.min(worst, d)
      if d < 0.045 then
        fails = true
        if bad < 12 then print(accent, bg, a, names[j], ("%.3f"):format(d)) end
      end
    end
    if c < floor and bad < 12 then print(accent, bg, a, ("contrast %.2f"):format(c)) end
    if fails then bad = bad + 1 end
    for _, d in ipairs({ p.add, p.del, p.change }) do
      if a ~= "comment" and P.contrast(p[a], d) < 3 then bad = bad + 1; print(accent, a, "on diff") end
    end
  end
  if P.distance(p.add, p.del) < 0.06 then bad = bad + 1; print(accent, "add looks like del") end
end
for _, bg in ipairs({ "#000000", "#111111", "#1a1b1e" }) do
  for h = 0, 355, 5 do
    for _, c in ipairs({ 0.03, 0.08, 0.15, 0.25 }) do
      for _, l in ipairs({ 0.3, 0.55, 0.8, 0.95 }) do check(P.hex(l, c, h), bg) end
    end
  end
  for _, a in ipairs({ "#000000", "#ffffff", "#e0e0e0", "#808080", "#ff0000", "#00ff00", "#0000ff", "#ffff00" }) do check(a, bg) end
end
print(("%d palettes, closest pair %.3f, lowest contrast %.1f, %d problems"):format(n, worst, low, bad))
os.exit(bad == 0 and 0 or 1)
