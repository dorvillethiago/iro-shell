-- Every color comes from one accent, in OKLCH: L lightness, C color strength, H hue.
local M = {}

local function lin(v)
  return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
end
local function gam(v)
  return v <= 0.0031308 and v * 12.92 or 1.055 * v ^ (1 / 2.4) - 0.055
end
local function cbrt(v)
  return v < 0 and -((-v) ^ (1 / 3)) or v ^ (1 / 3)
end
local function clamp(v, a, b)
  return math.max(a, math.min(b, v))
end

local function rgb(hex)
  local r, g, b = hex:match("^#(%x%x)(%x%x)(%x%x)$")
  return lin(tonumber(r, 16) / 255), lin(tonumber(g, 16) / 255), lin(tonumber(b, 16) / 255)
end

function M.lab(hex)
  local r, g, b = rgb(hex)
  local l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
  local m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
  local s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
  return 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
end

local function to_rgb(L, C, H)
  local a, b = C * math.cos(math.rad(H)), C * math.sin(math.rad(H))
  local l = (L + 0.3963377774 * a + 0.2158037573 * b) ^ 3
  local m = (L - 0.1055613458 * a - 0.0638541728 * b) ^ 3
  local s = (L - 0.0894841775 * a - 1.2914855480 * b) ^ 3
  return { 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s }
end

-- Colors a screen can't show keep their lightness and hue, and lose strength
function M.hex(L, C, H)
  L = clamp(L, 0, 1)
  local out
  for _ = 0, 60 do
    out = to_rgb(L, C, H)
    if math.min(unpack(out)) >= -0.0005 and math.max(unpack(out)) <= 1.0005 then
      break
    end
    C = C * 0.95
  end
  for i = 1, 3 do
    out[i] = math.floor(gam(clamp(out[i], 0, 1)) * 255 + 0.5)
  end
  return ("#%02x%02x%02x"):format(unpack(out))
end

function M.contrast(a, b)
  local function y(h)
    local r, g, bl = rgb(h)
    return 0.2126 * r + 0.7152 * g + 0.0722 * bl
  end
  local p, q = y(a), y(b)
  return (math.max(p, q) + 0.05) / (math.min(p, q) + 0.05)
end

function M.distance(a, b)
  local l1, a1, b1 = M.lab(a)
  local l2, a2, b2 = M.lab(b)
  return math.sqrt((l1 - l2) ^ 2 + (a1 - a2) ^ 2 + (b1 - b2) ^ 2)
end

function M.mix(a, b, t)
  local out = {}
  for i = 2, 6, 2 do
    local x, y = tonumber(a:sub(i, i + 1), 16), tonumber(b:sub(i, i + 1), 16)
    out[#out + 1] = math.floor(x + (y - x) * t + 0.5)
  end
  return ("#%02x%02x%02x"):format(unpack(out))
end

-- Syntax roles: lightness, strength and hue shift from the accent
M.roles = { "keyword", "func", "type", "string", "const" }
local TINT = {
  keyword = { 0.76, 1.00, 0 },
  func = { 0.87, 0.75, -40 },
  type = { 0.81, 0.85, 45 },
  string = { 0.84, 0.75, 85 },
  const = { 0.73, 0.95, -85 },
}
local MONO = { keyword = 1.00, func = 0.845, type = 0.785, string = 0.73, const = 0.675 }

function M.build(t)
  local L, a, b = M.lab(t.accent)
  local C, H = math.sqrt(a * a + b * b), math.deg(math.atan2(b, a))
  local mono = C < 0.025
  -- A translucent window over a bright wallpaper: what dim text really sits on
  local glass = M.mix(t.background, "#ffffff", 0.12)
  local function visible(l, c, floor)
    while M.contrast(M.hex(l, c, H), glass) < floor do
      l = l + 0.005
    end
    return M.hex(l, c, H)
  end
  local function readable(l, c, h, floor)
    local hex = M.hex(l, c, h)
    while M.contrast(hex, t.background) < floor and l < 1 do
      l = l + 0.01
      hex = M.hex(l, c, h)
    end
    return hex
  end
  local p = { bg = t.background, mono = mono }
  for role, v in pairs(TINT) do
    if mono then
      p[role] = M.hex(MONO[role], 0, 0)
    else
      p[role] = readable(v[1], clamp(C, 0.075, 0.15) * v[2], H + v[3], 6)
    end
  end
  local tint = mono and 0 or 0.012
  p.accent = mono and t.accent or readable(clamp(L, 0.72, 0.86), math.min(C, 0.16), H, 6)
  p.fg = M.hex(0.92, tint, H)
  p.punct = M.hex(0.66, tint * 1.5, H)
  p.comment = visible(0.60, tint * 2, 3)
  p.faint = M.hex(0.40, tint * 1.5, H)
  p.number = visible(0.48, tint * 1.5, 1.9)
  p.line = M.mix(t.background, p.fg, 0.06)
  p.raised = M.mix(t.background, p.fg, 0.10)
  p.select = M.mix(t.background, p.accent, 0.24)
  p.match = M.mix(t.background, p.accent, 0.40)

  -- Meaning, never the accent: a deletion must not look like an addition
  p.red, p.green, p.yellow, p.blue = "#f0717b", "#8fce7e", "#e5c07b", "#6cb6ff"
  p.add = M.mix(t.background, "#3fb950", 0.20)
  p.del = M.mix(t.background, "#f85149", 0.22)
  p.change = M.mix(t.background, "#6cb6ff", 0.12)
  p.text = M.mix(t.background, "#6cb6ff", 0.32)
  return p
end

return M
