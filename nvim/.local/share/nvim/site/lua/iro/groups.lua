return function(p)
  local none = "NONE"
  local g = {
    Normal = { fg = p.fg, bg = none }, NormalNC = "Normal", NormalFloat = { fg = p.fg, bg = none },
    FloatBorder = { fg = p.faint }, FloatTitle = { fg = p.accent }, WinSeparator = { fg = p.faint },
    SignColumn = { bg = none }, FoldColumn = { fg = p.faint }, Folded = { fg = p.comment, bg = p.line },
    LineNr = { fg = p.number }, CursorLineNr = { fg = p.accent }, CursorLine = { bg = p.select },
    CursorColumn = { bg = p.line }, ColorColumn = { bg = p.line }, Cursor = { fg = p.bg, bg = p.accent },
    Visual = { bg = p.select }, Search = { bg = p.select, fg = p.fg }, CurSearch = { bg = p.accent, fg = p.bg },
    IncSearch = "CurSearch", Substitute = "CurSearch", MatchParen = { bg = p.match, bold = true },
    Pmenu = { fg = p.fg, bg = none }, PmenuSel = { bg = p.select }, PmenuSbar = { bg = none }, PmenuThumb = { bg = p.faint },
    StatusLine = { fg = p.punct, bg = none }, StatusLineNC = { fg = p.comment, bg = none },
    TabLine = { fg = p.comment, bg = none }, TabLineSel = { fg = p.accent, bg = none }, TabLineFill = { bg = none },
    WinBar = { fg = p.punct, bg = none }, WinBarNC = { fg = p.comment, bg = none },
    NonText = { fg = p.faint }, Whitespace = { fg = p.faint }, SpecialKey = { fg = p.faint }, EndOfBuffer = { fg = p.faint },
    Conceal = { fg = p.comment }, Directory = { fg = p.accent }, Title = { fg = p.accent, bold = true },
    Question = { fg = p.accent }, MoreMsg = { fg = p.accent }, ModeMsg = { fg = p.punct },
    ErrorMsg = { fg = p.red }, WarningMsg = { fg = p.yellow }, QuickFixLine = { bg = p.select },
    WildMenu = "PmenuSel", Underlined = { underline = true },

    Comment = { fg = p.comment, italic = true }, Keyword = { fg = p.keyword, bold = p.mono or nil },
    Statement = "Keyword", Conditional = "Keyword", Repeat = "Keyword", Exception = "Keyword", Include = "Keyword",
    PreProc = "Keyword", StorageClass = "Keyword", Label = "Keyword", Operator = { fg = p.punct },
    Function = { fg = p.func }, Type = { fg = p.type }, Structure = "Type", Typedef = "Type",
    String = { fg = p.string }, Character = "String", Constant = { fg = p.const }, Number = "Constant",
    Boolean = "Constant", Float = "Constant", Identifier = { fg = p.fg }, Special = { fg = p.const },
    Delimiter = { fg = p.punct }, Tag = { fg = p.keyword }, Todo = { fg = p.bg, bg = p.accent }, Error = { fg = p.red },
    ["@variable"] = { fg = p.fg }, ["@variable.builtin"] = { fg = p.const }, ["@variable.parameter"] = { fg = p.fg },
    ["@variable.member"] = { fg = p.fg }, ["@property"] = { fg = p.fg }, ["@constructor"] = { fg = p.type },
    ["@module"] = { fg = p.fg }, ["@constant.builtin"] = "Constant", ["@type.builtin"] = "Type",
    ["@function.builtin"] = "Function", ["@keyword.operator"] = "Keyword", ["@punctuation"] = { fg = p.punct },
    ["@string.escape"] = { fg = p.const }, ["@string.regexp"] = { fg = p.const },
    ["@tag"] = { fg = p.type }, ["@tag.builtin"] = { fg = p.keyword }, ["@tag.attribute"] = { fg = p.func },
    ["@tag.delimiter"] = { fg = p.punct }, ["@markup.heading"] = { fg = p.accent, bold = true },
    ["@markup.link"] = { fg = p.accent, underline = true }, ["@markup.raw"] = { fg = p.string },
    ["@markup.strong"] = { bold = true }, ["@markup.italic"] = { italic = true },
    ["@lsp.type.variable"] = {}, ["@lsp.type.property"] = {}, ["@lsp.type.parameter"] = {},

    DiffAdd = { bg = p.add }, DiffDelete = { fg = p.red, bg = p.del }, DiffChange = { bg = p.change }, DiffText = { bg = p.text },
    Added = { fg = p.green }, Removed = { fg = p.red }, Changed = { fg = p.blue },
    GitSignsAdd = "Added", GitSignsDelete = "Removed", GitSignsChange = "Changed",
    DiffviewDiffDelete = { fg = p.faint }, DiffviewDiffAddAsDelete = { bg = p.del },
    DiffviewFilePanelTitle = { fg = p.accent }, DiffviewFilePanelCounter = { fg = p.punct },
    DiffviewFilePanelInsertions = "Added", DiffviewFilePanelDeletions = "Removed",
    DiffviewStatusAdded = "Added", DiffviewStatusUntracked = "Added", DiffviewStatusModified = "Changed",
    DiffviewStatusDeleted = "Removed",

    LspReferenceText = { bg = p.raised }, LspReferenceRead = { bg = p.raised }, LspReferenceWrite = { bg = p.raised },
    LspInlayHint = { fg = p.comment }, LspSignatureActiveParameter = { bg = p.select },

    WhichKey = { fg = p.accent }, WhichKeyGroup = { fg = p.func }, WhichKeyDesc = { fg = p.fg }, WhichKeySeparator = { fg = p.faint },
    WhichKeyNormal = "NormalFloat", FlashLabel = { fg = p.bg, bg = p.accent, bold = true }, FlashBackdrop = { fg = p.comment },
    SnacksPickerMatch = { fg = p.accent, bold = true }, SnacksPickerDir = { fg = p.comment }, SnacksPickerListCursorLine = { bg = p.select },
    SnacksIndent = { fg = p.raised }, SnacksIndentScope = { fg = p.faint }, SnacksDashboardHeader = { fg = p.accent },
    SnacksDashboardIcon = { fg = p.accent }, SnacksDashboardKey = { fg = p.const }, SnacksDashboardDesc = { fg = p.fg },
    SnacksDashboardFooter = { fg = p.comment }, BlinkCmpMenuBorder = "FloatBorder", BlinkCmpLabelMatch = { fg = p.accent },
    BlinkCmpGhostText = { fg = p.faint }, NoiceCmdlineIcon = { fg = p.accent }, NoiceCmdlinePopupBorder = { fg = p.accent },
    TroubleNormal = "Normal", TroubleNormalNC = "Normal",
  }
  for name, color in pairs({ Error = p.red, Warn = p.yellow, Info = p.blue, Hint = p.punct, Ok = p.green }) do
    g["Diagnostic" .. name] = { fg = color }
    g["DiagnosticUnderline" .. name] = { undercurl = true, sp = color }
  end
  for name, color in pairs({ Bad = p.red, Cap = p.yellow, Local = p.blue, Rare = p.punct }) do
    g["Spell" .. name] = { undercurl = true, sp = color }
  end
  return g
end
