-- Curated theme palette for Neovim, read from ~/.cache/theme/theme.json.
-- Supports both dark and light themes directly from the theme's UI and ANSI colors.
local M = {}

local function clamp(v, a, b)
  return math.max(a, math.min(b, v))
end

local function is_hex(s)
  return type(s) == "string" and s:match("^#%x%x%x%x%x%x$") ~= nil
end

local function pick(val, fallback)
  return is_hex(val) and val or fallback
end

function M.mix(a, b, t)
  local out = {}
  for i = 2, 6, 2 do
    local x, y = tonumber(a:sub(i, i + 1), 16), tonumber(b:sub(i, i + 1), 16)
    out[#out + 1] = math.floor(clamp(x + (y - x) * t, 0, 255) + 0.5)
  end
  return ("#%02x%02x%02x"):format(unpack(out))
end

function M.contrast(a, b)
  local function lin(v)
    return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
  end
  local function lum(h)
    local r, g, bl = h:match("^#(%x%x)(%x%x)(%x%x)$")
    return 0.2126 * lin(tonumber(r, 16) / 255)
      + 0.7152 * lin(tonumber(g, 16) / 255)
      + 0.0722 * lin(tonumber(bl, 16) / 255)
  end
  local p, q = lum(a), lum(b)
  return (math.max(p, q) + 0.05) / (math.min(p, q) + 0.05)
end

M.roles = { "keyword", "func", "type", "string", "const" }

function M.build(t)
  local light = t.light == true
  local bg = pick(t.background, light and "#ffffff" or "#1a1b26")
  local fg = pick(t.foreground, light and "#1f2328" or "#c0caf5")
  local accent = pick(t.accent, light and "#0969da" or "#7aa2f7")
  local comment = pick(t.foreground_muted, light and "#59636e" or "#7e89b3")
  local surface = pick(t.surface, M.mix(bg, fg, 0.05))
  local surface_variant = pick(t.surface_variant, M.mix(bg, fg, 0.09))
  local border = pick(t.border, M.mix(bg, fg, 0.18))
  local selection = pick(t.selection_bg, M.mix(bg, accent, 0.24))

  local ansi = type(t.ansi) == "table" and type(t.ansi.normal) == "table" and t.ansi.normal or {}
  local bright = type(t.ansi) == "table" and type(t.ansi.bright) == "table" and t.ansi.bright or {}

  local red = pick(ansi.red, light and "#cf222e" or "#f7768e")
  local green = pick(ansi.green, light and "#116329" or "#9ece6a")
  local yellow = pick(ansi.yellow, light and "#9a6700" or "#e0af68")
  local blue = pick(ansi.blue, light and "#0969da" or "#7aa2f7")
  local magenta = pick(ansi.magenta, light and "#8250df" or "#bb9af7")
  local cyan = pick(ansi.cyan, light and "#1b7c83" or "#7dcfff")

  local p = {
    light = light,
    mono = false,
    bg = bg,
    fg = fg,
    accent = accent,
    comment = comment,
    punct = M.mix(fg, comment, 0.45),
    faint = border,
    number = M.mix(bg, comment, 0.8),
    line = surface,
    raised = surface_variant,
    select = selection,
    match = M.mix(bg, accent, light and 0.28 or 0.38),

    keyword = magenta,
    func = blue,
    type = cyan,
    string = green,
    const = yellow,

    red = red,
    green = green,
    yellow = yellow,
    blue = blue,
    add = M.mix(bg, green, light and 0.16 or 0.20),
    del = M.mix(bg, red, light and 0.16 or 0.22),
    change = M.mix(bg, blue, light and 0.12 or 0.14),
    text = M.mix(bg, blue, light and 0.24 or 0.30),

    ansi_normal = {
      pick(ansi.black, bg), red, green, yellow, blue, magenta, cyan, pick(ansi.white, fg),
    },
    ansi_bright = {
      pick(bright.black, comment), pick(bright.red, red), pick(bright.green, green),
      pick(bright.yellow, yellow), pick(bright.blue, blue), pick(bright.magenta, magenta),
      pick(bright.cyan, cyan), pick(bright.white, fg),
    },
  }
  return p
end

return M
