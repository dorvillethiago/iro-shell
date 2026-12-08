local p = require("iro").palette()
local function mode(color)
  return { a = { fg = p.bg, bg = color }, b = { fg = p.fg, bg = "NONE" }, c = { fg = p.punct, bg = "NONE" } }
end
return {
  normal = mode(p.accent), insert = mode(p.string), visual = mode(p.func), replace = mode(p.red),
  command = mode(p.type), terminal = mode(p.string),
  inactive = { a = { fg = p.comment, bg = "NONE" }, b = { fg = p.comment, bg = "NONE" }, c = { fg = p.comment, bg = "NONE" } },
}
