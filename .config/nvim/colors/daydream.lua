-- daydream: a light colorscheme inspired by pinkmare (Matsuuu/pinkmare, MIT).
--
-- The dark original puts cream text (#fae8b6) on a blue-grey background with
-- hot pink (#ff38a2) as the protagonist. This light variant swaps the roles:
-- the cream becomes the paper, the dark plum (#472541) becomes the ink, and
-- every accent is deepened just enough to stay readable on cream while
-- keeping its hue. Highlight-group assignments mostly follow pinkmare's,
-- rebalanced so the hot pink stays the protagonist without covering the
-- whole screen: strings/numbers are olive, variables a muted mauve, and
-- the large washes (cursor line, visual, search) are cream/apricot/amber
-- rather than pink.

local M = {}

M.palette = {
  -- surfaces
  bg0 = "#fdf6ec", -- editor background (pinkmare's fg cream, promoted)
  bg1 = "#f7e9dc", -- cursor line / sign & fold column wash (warm cream)
  bg2 = "#f8e9dc", -- popup menu
  bg3 = "#f2dcc4", -- status line
  bg4 = "#e0c6a8", -- window separator
  bg_float = "#fffaf2",
  bg_visual = "#f2d8c4", -- pale apricot,
  bg_search = "#f6d9a7", -- amber wash,
  bg_red = "#f2448b", -- pinkmare's bg_red, unchanged
  bg_green = "#e2efc9", -- diff add
  bg_blue = "#d9ece5", -- diff change
  bg_red_pale = "#f8e8e0", -- diff delete / diagnostic error tint (muted rose-tan)

  -- ink & accents (hues from pinkmare, deepened for a light background)
  fg = "#472541", -- pinkmare's bg1 plum, demoted to ink
  red = "#d11774", -- hot pink protagonist, slightly muted (dark: #ff38a2)
  orange = "#c25e10", -- dark: #ffb347
  yellow = "#96600a", -- amber (dark: #ffc85b)
  green = "#4c7820", -- dark: #9cd162
  cyan = "#3a7557", -- sage (dark: #87c095)
  blue = "#835964", -- dusty rose greyed toward mauve-plum (dark: #eba4ac)
  purple = "#8a5fc0", -- lavender (dark: #d9bcef)
  rose = "#b04a72", -- dusty rose; properties/fields (2026-12-20, rose-family revision)
  sky = "#7a5aa0", -- mauve purple; types/classes (2026-12-20)
  gold = "#5d7d2a", -- olive; strings/numbers, out of the pink family (dark gold #fff0f5 glowed pale)
  grey = "#877468", -- line numbers, non-text (warm grey)
  light_grey = "#7a6a66", -- comments
  fold_fg = "#7d665c",
  border = "#d8c2b2", -- neutral tan, not pink,

  -- Menus, Markdown, diagnostics and terminal accents
  bg_selected = "#f7dcb0",
  bg_scroll = "#f0ddc9",
  bg_thumb = "#d9bfa5",
  bg_inline = "#f0f3e2",
  bg_code = "#f6ecd9",
  bg_quote = "#faf3e7",
  bg_hint = "#e9f0da",
  term_white = "#e8dcc8",
  term_green = "#6da544",
  term_yellow = "#c98a1b",
  term_blue = "#b98a92",
  term_purple = "#a67fd1",
  term_cyan = "#5da383",
}

local defaults = {
  transparent_background = false,
  italic_comment = true,
  italic_string = false,
  italic_keyword = false,
  bold = true,
  palette = {}, -- per-color overrides, e.g. { red = "#ff38a2" }
}

local config = vim.deepcopy(defaults)

function M.setup(opts)
  config = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
end

function M.load()
  if vim.g.colors_name then
    vim.cmd("highlight clear")
  end
  if vim.fn.exists("syntax_on") == 1 then
    vim.cmd("syntax reset")
  end
  vim.o.background = "light"
  vim.o.termguicolors = true
  vim.g.colors_name = "daydream"

  local p = vim.tbl_extend("force", M.palette, config.palette, vim.g.daydream_palette or {})
  local none = "NONE"
  local bg = config.transparent_background and none or p.bg0
  local bold = config.bold and true or nil
  local italic_comment = config.italic_comment and true or nil
  local italic_string = config.italic_string and true or nil
  local italic_keyword = config.italic_keyword and true or nil

  local function hl(group, opts)
    vim.api.nvim_set_hl(0, group, opts)
  end
  local function link(group, target)
    vim.api.nvim_set_hl(0, group, { link = target })
  end

  -- UI ---------------------------------------------------------------------
  hl("Normal", { fg = p.fg, bg = bg })
  hl("NormalNC", { fg = p.fg, bg = bg })
  hl("Terminal", { fg = p.fg, bg = bg })
  hl("EndOfBuffer", { fg = p.bg0, bg = bg })
  hl("SignColumn", { fg = p.fg, bg = bg })
  hl("FoldColumn", { fg = p.grey, bg = config.transparent_background and none or p.bg1 })
  hl("Folded", { fg = p.fold_fg, bg = config.transparent_background and none or p.bg1, italic = italic_comment })
  hl("ColorColumn", { bg = p.bg1 })
  hl("CursorColumn", { bg = p.bg1 })
  hl("CursorLine", { bg = p.bg1 })
  hl("LineNr", { fg = p.grey })
  hl("LineNrAbove", { fg = p.grey })
  hl("LineNrBelow", { fg = p.grey })
  hl("CursorLineNr", { fg = p.red, bg = p.bg1, bold = bold })
  hl("Cursor", { fg = p.bg0, bg = p.red })
  hl("lCursor", { fg = p.bg0, bg = p.red })
  hl("CursorIM", { fg = p.bg0, bg = p.fg })
  hl("Conceal", { fg = p.grey })
  hl("NonText", { fg = p.grey })
  hl("Whitespace", { fg = p.border })
  hl("SpecialKey", { fg = p.blue })
  hl("Directory", { fg = p.green })
  hl("Title", { fg = p.purple, bold = bold })
  hl("Question", { fg = p.yellow, bold = bold })
  hl("ErrorMsg", { fg = p.red, bold = bold, underline = true })
  hl("WarningMsg", { fg = p.yellow, bold = bold })
  hl("ModeMsg", { fg = p.fg, bold = bold })
  hl("MoreMsg", { fg = p.blue, bold = bold })
  hl("Search", { fg = p.fg, bg = p.bg_search, bold = bold })
  hl("IncSearch", { fg = p.bg0, bg = p.red, bold = bold })
  link("CurSearch", "IncSearch")
  hl("MatchParen", { fg = p.red, bg = p.bg1, bold = bold })
  hl("Visual", { bg = p.bg_visual })
  hl("VisualNOS", { fg = p.fg, bg = p.bg_selected, underline = true })
  hl("Pmenu", { fg = p.fg, bg = p.bg2 })
  hl("PmenuSel", { fg = p.fg, bg = p.bg_selected, bold = bold })
  hl("PmenuSbar", { bg = p.bg_scroll })
  hl("PmenuThumb", { bg = p.bg_thumb })
  hl("PmenuKind", { fg = p.purple, bg = p.bg2 })
  hl("PmenuKindSel", { fg = p.purple, bg = p.bg_selected, bold = bold })
  hl("PmenuExtra", { fg = p.grey, bg = p.bg2 })
  hl("PmenuExtraSel", { fg = p.grey, bg = p.bg_selected })
  hl("WildMenu", { fg = p.bg0, bg = p.red, bold = bold })
  hl("StatusLine", { fg = p.fg, bg = p.bg3 })
  hl("StatusLineNC", { fg = p.grey, bg = p.bg1 })
  hl("StatusLineTerm", { fg = p.fg, bg = p.bg3 })
  hl("StatusLineTermNC", { fg = p.grey, bg = p.bg1 })
  hl("TabLine", { fg = p.purple, bg = p.bg0 })
  hl("TabLineFill", { fg = p.grey, bg = p.bg0 })
  hl("TabLineSel", { fg = p.red, bg = p.bg0, bold = bold })
  hl("WinBar", { fg = p.fg, bg = bg })
  hl("WinBarNC", { fg = p.grey, bg = bg })
  hl("VertSplit", { fg = p.bg4 })
  hl("WinSeparator", { fg = p.bg4 })
  hl("NormalFloat", { fg = p.fg, bg = p.bg_float })
  hl("FloatBorder", { fg = p.border, bg = p.bg_float })
  hl("FloatTitle", { fg = p.fg, bg = p.bg_float, bold = bold })
  hl("QuickFixLine", { fg = p.blue, bg = p.bg1, bold = bold })
  hl("Debug", { fg = p.yellow })
  hl("DebugBreakpointLine", { fg = p.bg0, bg = p.green })
  hl("ToolbarLine", { bg = p.bg2 })
  hl("ToolbarButton", { fg = p.fg, bg = p.bg3, bold = bold })
  hl("LspReferenceText", { bg = p.bg1 })
  hl("LspReferenceRead", { bg = p.bg1 })
  hl("LspReferenceWrite", { bg = p.bg_visual, underline = true })
  hl("LspInlayHint", { fg = p.grey, bg = p.bg1, italic = italic_comment })

  -- Diff -------------------------------------------------------------------
  hl("DiffAdd", { bg = p.bg_green })
  hl("DiffChange", { bg = p.bg_blue })
  hl("DiffDelete", { fg = p.red, bg = p.bg_red_pale })
  hl("DiffText", { bg = "#bfe0d2", bold = bold })
  hl("Added", { fg = p.green })
  hl("Changed", { fg = p.yellow })
  hl("Removed", { fg = p.red })

  -- Spell ------------------------------------------------------------------
  hl("SpellBad", { fg = p.red, undercurl = true, sp = p.red })
  hl("SpellCap", { fg = p.yellow, undercurl = true, sp = p.yellow })
  hl("SpellLocal", { fg = p.blue, undercurl = true, sp = p.blue })
  hl("SpellRare", { fg = p.purple, undercurl = true, sp = p.purple })

  -- Diagnostics ------------------------------------------------------------
  local diag = {
    Error = p.red,
    Warn = p.yellow,
    Info = p.purple,
    Hint = p.gold,
    Ok = p.green,
  }
  local diag_tint = {
    Error = p.bg_red_pale,
    Warn = "#f7ecd2",
    Info = "#f0e8f8",
    Hint = p.bg_hint,
    Ok = p.bg_green,
  }
  for name, color in pairs(diag) do
    hl("Diagnostic" .. name, { fg = color })
    hl("DiagnosticSign" .. name, { fg = color })
    hl("DiagnosticFloating" .. name, { fg = color, bg = p.bg_float })
    hl("DiagnosticVirtualText" .. name, { fg = color, bg = diag_tint[name] })
    hl("DiagnosticUnderline" .. name, { undercurl = true, sp = color })
  end

  -- Base syntax (assignments follow pinkmare) ------------------------------
  hl("Comment", { fg = p.light_grey, italic = italic_comment })
  hl("SpecialComment", { fg = p.light_grey, italic = italic_comment })
  hl("Todo", { fg = p.purple, italic = italic_comment, bold = bold })
  hl("String", { fg = p.gold, italic = italic_string })
  hl("Character", { fg = p.green })
  hl("Number", { fg = p.orange })
  hl("Float", { fg = p.orange })
  hl("Boolean", { fg = p.red })
  hl("Constant", { fg = p.cyan, bold = bold })
  hl("Identifier", { fg = p.fg })
  hl("Function", { fg = p.yellow, bold = bold })
  hl("Statement", { fg = p.red, italic = italic_keyword })
  hl("Conditional", { fg = p.red, italic = italic_keyword })
  hl("Repeat", { fg = p.red, italic = italic_keyword })
  hl("Label", { fg = p.red })
  hl("Operator", { fg = p.orange })
  hl("Keyword", { fg = p.purple, italic = italic_keyword })
  hl("Exception", { fg = p.red, italic = italic_keyword })
  hl("PreProc", { fg = p.purple, italic = italic_keyword })
  hl("Include", { fg = p.purple, italic = italic_keyword })
  hl("Define", { fg = p.purple, italic = italic_keyword })
  hl("Macro", { fg = p.cyan })
  hl("PreCondit", { fg = p.purple, italic = italic_keyword })
  hl("Type", { fg = p.sky, bold = bold })
  hl("StorageClass", { fg = p.purple, bold = bold })
  hl("Structure", { fg = p.red })
  hl("Typedef", { fg = p.purple })
  hl("Special", { fg = p.yellow })
  hl("SpecialChar", { fg = p.yellow })
  hl("Tag", { fg = p.purple })
  hl("Delimiter", { fg = p.fg })
  hl("Error", { fg = p.red })
  hl("Ignore", { fg = p.grey })
  hl("Underlined", { underline = true })

  -- Color-named helper groups (pinkmare convention, for plugin links) ------
  local named = {
    Fg = p.fg,
    Grey = p.grey,
    Gold = p.gold,
    Yellow = p.yellow,
    Blue = p.blue,
    Red = p.red,
    Orange = p.orange,
    Purple = p.purple,
    Green = p.green,
    Cyan = p.cyan,
  }
  for name, color in pairs(named) do
    hl(name, { fg = color })
    hl(name .. "Sign", { fg = color })
  end
  hl("RedItalic", { fg = p.red, italic = true })
  hl("OrangeItalic", { fg = p.orange, italic = true })
  hl("PurpleItalic", { fg = p.purple, italic = true })

  -- Tree-sitter captures (assignments follow pinkmare) ---------------------
  hl("@error", { fg = p.red })
  hl("@punctuation.delimiter", { fg = p.orange })
  hl("@punctuation.bracket", { fg = p.fg })
  hl("@punctuation.special", { fg = p.fg })
  hl("@constant", { fg = p.yellow })
  hl("@constant.builtin", { fg = p.cyan })
  hl("@constant.macro", { fg = p.purple })
  hl("@string", { fg = p.gold, italic = italic_string })
  hl("@string.regexp", { fg = p.gold })
  hl("@string.escape", { fg = p.yellow })
  hl("@string.special", { fg = p.orange })
  hl("@string.special.symbol", { fg = p.orange })
  hl("@character", { fg = p.yellow })
  hl("@character.special", { fg = p.yellow })
  hl("@number", { fg = p.orange })
  hl("@boolean", { fg = p.red })
  hl("@attribute", { fg = p.yellow })
  hl("@module", { fg = p.orange })
  hl("@function", { fg = p.purple })
  hl("@function.builtin", { fg = p.purple })
  hl("@function.call", { fg = p.purple })
  hl("@function.macro", { fg = p.purple })
  hl("@function.method", { fg = p.purple })
  hl("@function.method.call", { fg = p.purple })
  hl("@constructor", { fg = p.sky })
  hl("@variable", { fg = p.fg })
  hl("@variable.builtin", { fg = p.purple })
  hl("@variable.parameter", { fg = p.blue })
  hl("@variable.member", { fg = p.rose })
  hl("@property", { fg = p.rose })
  hl("@label", { fg = p.orange })
  hl("@keyword", { fg = p.red, italic = italic_keyword })
  hl("@keyword.conditional", { fg = p.red, italic = italic_keyword })
  hl("@keyword.repeat", { fg = p.red, italic = italic_keyword })
  hl("@keyword.exception", { fg = p.red, italic = italic_keyword })
  hl("@keyword.function", { fg = p.red, italic = italic_keyword })
  hl("@keyword.return", { fg = p.red, italic = italic_keyword })
  hl("@keyword.import", { fg = p.red, italic = italic_keyword })
  hl("@keyword.operator", { fg = p.red })
  hl("@operator", { fg = p.orange })
  hl("@type", { fg = p.sky })
  hl("@type.builtin", { fg = p.orange })
  hl("@type.definition", { fg = p.sky })
  hl("@comment", { fg = p.light_grey, italic = italic_comment })
  hl("@comment.error", { fg = p.red, bold = bold })
  hl("@comment.warning", { fg = p.yellow, bold = bold })
  hl("@comment.todo", { fg = p.purple, bold = bold })
  hl("@comment.note", { fg = p.cyan, bold = bold })
  -- Markup: body text stays plum ink, but the structural elements carry
  -- colour (purple/orange/olive/sage) so a Markdown page does not read as
  -- near-black. Pink stays reserved for H1 and other small signposts.
  hl("@markup.strong", { fg = p.purple, bold = true })
  hl("@markup.italic", { fg = p.blue, italic = true })
  hl("@markup.strikethrough", { fg = p.light_grey, strikethrough = true })
  hl("@markup.underline", { fg = p.cyan, underline = true })
  hl("@markup.raw", { fg = p.gold, bg = p.bg_inline })
  hl("@markup.raw.block", { fg = p.gold, bg = p.bg_code })
  hl("@markup.link", { fg = p.grey })
  hl("@markup.link.label", { fg = p.purple, bold = bold })
  hl("@markup.link.url", { fg = p.cyan, underline = true })
  hl("@markup.heading", { fg = p.purple, bold = true })
  hl("@markup.list", { fg = p.orange })
  hl("@markup.list.checked", { fg = p.green, bold = bold })
  hl("@markup.list.unchecked", { fg = p.orange })
  hl("@markup.quote", { fg = p.light_grey, bg = p.bg_quote, italic = italic_comment })
  hl("@punctuation.special.markdown", { fg = p.cyan, bold = bold })
  hl("@tag", { fg = p.yellow })
  hl("@tag.attribute", { fg = p.blue })
  hl("@tag.delimiter", { fg = p.purple })
  hl("@diff.plus", { fg = p.green, bg = p.bg_green })
  hl("@diff.minus", { fg = p.red, bg = p.bg_red_pale })
  hl("@diff.delta", { fg = p.yellow, bg = p.bg_blue })

  -- Markdown headings: H1 keeps the pink signpost, H2-H6 step through the
  -- non-pink accents so the hierarchy is visible without going pink again.
  local headings = { p.red, p.purple, p.cyan, p.orange, p.green, p.yellow }
  local heading_tints = { "#f8e8e0", "#f5effb", "#e0efe6", "#fbf0dd", "#e8f2da", "#f8eeda" }
  hl("DaydreamMarkdownCode", { bg = p.bg_code })
  hl("DaydreamMarkdownQuote", { bg = p.bg_quote })
  for i = 1, 6 do
    hl("DaydreamMarkdownH" .. i, { bg = heading_tints[i] })
    hl(("@markup.heading.%d.markdown"):format(i), { fg = headings[i], bold = bold })
    hl(("RenderMarkdownH%d"):format(i), { fg = headings[i], bold = bold })
    hl(("RenderMarkdownH%dBg"):format(i), { fg = headings[i], bg = heading_tints[i], bold = bold })
    hl("markdownH" .. i, { fg = headings[i], bold = bold })
    hl("markdownH" .. i .. "Delimiter", { fg = headings[i], bold = bold })
  end
  -- render-markdown.nvim, same direction as the captures above
  hl("RenderMarkdownCode", { fg = p.gold, bg = p.bg_code })
  hl("RenderMarkdownCodeInline", { fg = p.gold, bg = p.bg_inline })
  hl("RenderMarkdownCodeBorder", { fg = p.orange, bg = p.bg_code })
  hl("RenderMarkdownCodeInfo", { fg = p.orange, bg = p.bg_code, italic = italic_comment })
  hl("RenderMarkdownQuote", { fg = p.cyan, bold = bold })
  for i = 1, 6 do
    hl(("RenderMarkdownQuote%d"):format(i), { fg = headings[i], bold = bold })
  end
  hl("RenderMarkdownTableHead", { fg = p.purple, bg = "#f5effb", bold = bold })
  hl("RenderMarkdownTableRow", { fg = p.fg })
  hl("RenderMarkdownTableFill", { fg = p.cyan })
  hl("RenderMarkdownBullet", { fg = p.orange })
  hl("RenderMarkdownChecked", { fg = p.green, bold = bold })
  hl("RenderMarkdownUnchecked", { fg = p.orange })
  hl("RenderMarkdownTodo", { fg = p.yellow, bold = bold })
  hl("RenderMarkdownLink", { fg = p.purple, bold = bold })
  hl("RenderMarkdownWikiLink", { fg = p.cyan, underline = true })
  hl("RenderMarkdownDash", { fg = p.purple })
  hl("RenderMarkdownSign", { fg = p.grey })
  hl("RenderMarkdownMath", { fg = p.cyan, italic = true })
  hl("RenderMarkdownInlineHighlight", { fg = p.fg, bg = p.bg_search })
  -- Legacy markdown syntax, aligned with the tree-sitter captures
  hl("markdownCode", { fg = p.gold, bg = p.bg_inline })
  hl("markdownCodeBlock", { fg = p.gold, bg = p.bg_code })
  hl("markdownCodeDelimiter", { fg = p.orange })
  hl("markdownBlockquote", { fg = p.light_grey, italic = italic_comment })
  link("markdownListMarker", "Orange")
  link("markdownOrderedListMarker", "Orange")
  hl("markdownRule", { fg = p.purple })
  hl("markdownLinkText", { fg = p.purple, bold = bold })
  hl("markdownUrl", { fg = p.cyan, underline = true })
  hl("markdownItalic", { fg = p.blue, italic = true })
  hl("markdownBold", { fg = p.purple, bold = true })
  hl("markdownBoldItalic", { fg = p.purple, bold = true, italic = true })

  -- LSP semantic tokens (assignments follow pinkmare) ----------------------
  hl("@lsp.type.class", { fg = p.sky })
  hl("@lsp.type.decorator", { fg = p.cyan })
  hl("@lsp.type.enum", { fg = p.red })
  hl("@lsp.type.enumMember", { fg = p.red })
  hl("@lsp.type.function", { fg = p.purple })
  hl("@lsp.type.interface", { fg = p.red })
  hl("@lsp.type.macro", { fg = p.purple })
  hl("@lsp.type.method", { fg = p.purple })
  hl("@lsp.type.namespace", { fg = p.orange })
  hl("@lsp.type.parameter", { fg = p.blue })
  hl("@lsp.type.property", { fg = p.rose })
  hl("@lsp.type.struct", { fg = p.red })
  hl("@lsp.type.type", { fg = p.sky })
  hl("@lsp.type.typeParameter", { fg = p.cyan })
  hl("@lsp.type.variable", { fg = p.fg })

  -- nvim-cmp ---------------------------------------------------------------
  hl("CmpItemAbbrDeprecated", { fg = p.grey, strikethrough = true })
  hl("CmpItemAbbrMatch", { fg = p.blue, bold = bold })
  hl("CmpItemAbbrMatchFuzzy", { fg = p.blue })
  hl("CmpItemKindVariable", { fg = p.blue })
  hl("CmpItemKindInterface", { fg = p.purple })
  hl("CmpItemKindText", { fg = p.gold })
  hl("CmpItemKindFunction", { fg = p.purple })
  hl("CmpItemKindMethod", { fg = p.yellow })
  hl("CmpItemKindKeyword", { fg = p.cyan })
  hl("CmpItemKindProperty", { fg = p.blue })
  hl("CmpItemKindUnit", { fg = p.cyan })
  hl("CmpItemKindClass", { fg = p.yellow })
  hl("CmpItemKindField", { fg = p.orange })

  -- DAP / DAP UI -------------------------------------------------------------
  hl("DapStopped", { fg = p.bg0, bg = p.red, bold = bold })
  for _, suffix in ipairs({ "", "NC" }) do
    hl("DapUIStepOver" .. suffix, { fg = p.cyan })
    hl("DapUIStepInto" .. suffix, { fg = p.cyan })
    hl("DapUIStepBack" .. suffix, { fg = p.cyan })
    hl("DapUIStepOut" .. suffix, { fg = p.cyan })
    hl("DapUIStop" .. suffix, { fg = p.red })
    hl("DapUIPlayPause" .. suffix, { fg = p.green })
    hl("DapUIRestart" .. suffix, { fg = p.green })
  end

  -- Misc plugins -------------------------------------------------------------
  hl("SnacksPickerSearch", { fg = p.orange, bold = bold })
  hl("QuickScopePrimary", { fg = p.cyan, underline = true })
  hl("QuickScopeSecondary", { fg = p.blue, underline = true })
  link("Blamer", "Grey")
  hl("UndotreeSavedBig", { fg = p.purple, bold = bold })
  link("UndotreeNode", "Orange")
  link("UndotreeNodeCurrent", "Red")
  link("UndotreeSeq", "Green")
  link("UndotreeNext", "Blue")
  link("UndotreeTimeStamp", "Grey")
  link("UndotreeHead", "Yellow")
  link("UndotreeBranch", "Yellow")
  link("UndotreeCurrent", "Cyan")
  link("UndotreeSavedSmall", "Purple")

  -- HTML / XML / CSS (legacy syntax, assignments follow pinkmare) ----------
  for i = 1, 6 do
    hl("htmlH" .. i, { fg = headings[i], bold = bold })
  end
  link("htmlTag", "Green")
  link("htmlEndTag", "Blue")
  link("htmlTagName", "OrangeItalic")
  link("htmlArg", "Cyan")
  link("htmlScriptTag", "Purple")
  link("htmlSpecialTagName", "RedItalic")
  link("xmlTag", "Green")
  link("xmlEndTag", "Blue")
  link("xmlTagName", "OrangeItalic")
  link("xmlAttrib", "Cyan")
  link("cssTagName", "PurpleItalic")
  link("cssClassName", "RedItalic")
  link("cssClassNameDot", "Red")
  link("cssFunctionName", "Yellow")
  link("cssAttr", "Orange")
  link("cssProp", "Cyan")
  link("cssPseudoClassId", "Blue")
  link("cssPseudoClass", "Purple")
  link("cssImportant", "RedItalic")
  link("cssColor", "Green")

  -- JavaScript / TypeScript / Python (legacy syntax) -------------------------
  link("javaScriptNull", "Cyan")
  link("javaScriptIdentifier", "Orange")
  link("javaScriptFunction", "RedItalic")
  link("javaScriptOperator", "Orange")
  link("javaScriptMember", "Cyan")
  link("jsThis", "Purple")
  link("jsUndefined", "Cyan")
  link("jsNull", "Cyan")
  link("jsSuper", "Purple")
  link("jsPrototype", "Purple")
  link("jsFunction", "Purple")
  link("jsGlobalObjects", "Blue")
  link("jsArrowFunction", "Purple")
  link("jsObjectProp", "Purple")
  link("jsVariableDef", "Blue")
  link("jsObjectKey", "Blue")
  link("jsExportDefault", "Red")
  link("jsTemplateBraces", "Yellow")
  link("jsSpreadOperator", "Red")
  link("jsModuleKeyword", "Blue")
  link("typescriptSource", "PurpleItalic")
  link("typescriptMessage", "Yellow")
  link("typescriptGlobalObjects", "Cyan")
  link("typescriptInterpolation", "Yellow")
  link("typescriptBraces", "Fg")
  link("typescriptParens", "Fg")
  link("typescriptMethodAccessor", "OrangeItalic")
  link("typescriptVariable", "Orange")
  link("typescriptVariableDeclaration", "Blue")
  link("typescriptTypeReference", "Yellow")
  link("typescriptEnumKeyword", "RedItalic")
  link("typescriptEnum", "Yellow")
  link("typescriptIdentifierName", "Cyan")
  link("typescriptProp", "Cyan")
  link("typescriptCall", "Blue")
  link("typescriptInterfaceName", "Yellow")
  link("typescriptEndColons", "Fg")
  link("typescriptMember", "Cyan")
  link("typescriptMemberOptionality", "Orange")
  link("typescriptObjectLabel", "Cyan")
  link("typescriptArrowFunc", "Purple")
  link("typescriptAbstract", "Orange")
  link("typescriptObjectColon", "Grey")
  link("typescriptTypeAnnotation", "Grey")
  link("typescriptAssign", "Orange")
  link("typescriptBinaryOp", "Orange")
  link("typescriptUnaryOp", "Orange")
  link("typescriptFuncComma", "Fg")
  link("typescriptClassName", "Yellow")
  link("typescriptClassHeritage", "Yellow")
  link("typescriptInterfaceHeritage", "Yellow")
  link("typescriptIdentifier", "Purple")
  link("typescriptGlobal", "Purple")
  link("typescriptOperator", "RedItalic")
  link("typescriptNodeGlobal", "PurpleItalic")
  link("typescriptExport", "PurpleItalic")
  link("typescriptDefaultParam", "Orange")
  link("typescriptImport", "PurpleItalic")
  link("typescriptTypeParameter", "Yellow")
  link("typescriptReadonlyModifier", "Orange")
  link("typescriptAccessibilityModifier", "Orange")
  link("typescriptAmbientDeclaration", "RedItalic")
  link("typescriptTemplateSubstitution", "Yellow")
  link("typescriptTemplateSB", "Yellow")
  link("typescriptExceptions", "RedItalic")
  link("typescriptCastKeyword", "RedItalic")
  link("typescriptOptionalMark", "Orange")
  link("typescriptBlock", "Fg")
  link("typescriptClassBlock", "Fg")
  link("typescriptObjectLiteral", "Fg")
  link("typescriptTypeArguments", "Fg")
  link("typescriptTypeBrackets", "Fg")
  link("typescriptConditionalParen", "Fg")
  link("typescriptDotNotation", "Grey")
  link("typescriptGlobalConsoleDot", "Grey")
  link("typescriptClassTypeParameter", "Yellow")
  hl("pythonFStringField", { fg = p.fg })
  hl("pythonFStringDelimiter", { fg = p.gold })

  -- Git: legacy diff / gitcommit / gitrebase syntax --------------------------
  -- diffview.nvim links its status letters to diffAdded & friends, which the
  -- runtime only defines once diff syntax loads; define them here so the
  -- letters are coloured in plugin buffers too.
  link("diffAdded", "Added")
  link("diffRemoved", "Removed")
  link("diffChanged", "Changed")
  hl("diffLine", { fg = p.purple, bg = p.bg3, bold = bold })
  hl("diffFile", { fg = p.fg, bold = bold })
  hl("diffOldFile", { fg = p.red, bold = bold })
  hl("diffNewFile", { fg = p.green, bold = bold })
  hl("diffIndexLine", { fg = p.purple })
  hl("diffSubname", { fg = p.blue })
  link("diffComment", "Comment")
  link("diffOnly", "Constant")
  link("diffIdentical", "Constant")
  link("diffDiffer", "Constant")
  link("diffBDiffer", "Constant")
  link("diffIsA", "Constant")
  link("diffNoEOL", "Constant")
  link("diffCommon", "Constant")

  hl("gitcommitSummary", { fg = p.fg, bold = bold })
  hl("gitcommitHeader", { fg = p.purple, bold = bold })
  hl("gitcommitBranch", { fg = p.purple, bold = bold })
  link("gitcommitNoBranch", "gitcommitBranch")
  link("gitcommitOnBranch", "Comment")
  link("gitcommitComment", "Comment")
  hl("gitcommitHash", { fg = p.light_grey, italic = italic_comment })
  hl("gitcommitType", { fg = p.yellow, bold = bold })
  hl("gitcommitSelectedType", { fg = p.green, bold = bold })
  hl("gitcommitDiscardedType", { fg = p.red, bold = bold })
  hl("gitcommitUnmergedType", { fg = p.orange, bold = bold })
  link("gitcommitNoChanges", "gitcommitHeader")
  hl("gitcommitFile", { fg = p.blue })
  link("gitcommitUntrackedFile", "gitcommitFile")
  link("gitcommitDiscardedFile", "gitcommitFile")
  link("gitcommitSelectedFile", "gitcommitFile")
  link("gitcommitUnmergedFile", "gitcommitFile")
  link("gitcommitArrow", "gitcommitComment")
  link("gitcommitDiscardedArrow", "gitcommitArrow")
  link("gitcommitSelectedArrow", "gitcommitArrow")
  link("gitcommitUnmergedArrow", "gitcommitArrow")
  hl("gitcommitTrailerToken", { fg = p.cyan })
  hl("gitcommitOverflow", { fg = p.red, bg = p.bg_red_pale })
  hl("gitcommitBlank", { fg = p.red, bg = p.bg_red_pale })

  hl("gitrebasePick", { fg = p.green, bold = bold })
  hl("gitrebaseReword", { fg = p.yellow, bold = bold })
  hl("gitrebaseEdit", { fg = p.purple, bold = bold })
  hl("gitrebaseSquash", { fg = p.cyan, bold = bold })
  hl("gitrebaseFixup", { fg = p.cyan, bold = bold })
  hl("gitrebaseExec", { fg = p.orange, bold = bold })
  hl("gitrebaseBreak", { fg = p.purple, bold = bold })
  hl("gitrebaseDrop", { fg = p.red, bold = bold, strikethrough = true })
  link("gitrebaseNoop", "Comment")
  hl("gitrebaseMerge", { fg = p.red, bold = bold })
  hl("gitrebaseLabel", { fg = p.purple, bold = bold })
  hl("gitrebaseReset", { fg = p.orange, bold = bold })
  hl("gitrebaseSummary", { fg = p.fg })
  hl("gitrebaseHash", { fg = p.light_grey, italic = italic_comment })
  link("gitrebaseCommit", "gitrebaseHash")
  link("gitrebaseMergeCommit", "gitrebaseCommit")
  link("gitrebaseComment", "Comment")
  link("gitrebaseMergeComment", "gitrebaseComment")
  hl("gitrebaseSquashError", { fg = p.red, bold = bold })
  hl("gitrebaseName", { fg = p.purple })

  -- Neogit -------------------------------------------------------------------
  -- Neogit derives its palette from generic groups (String -> "green",
  -- PreProc -> "yellow", Operator -> "cyan", ...), which scrambles the
  -- semantics on this theme: additions came out plum, section headers pale
  -- lavender at 3.4:1, inline word-diff as dark plum/pink blocks. Define
  -- the Neogit* groups explicitly; Neogit only fills in groups that are not
  -- already set, and re-runs that fill on ColorScheme, so these win in
  -- either load order. Pink stays a signpost: deletions' counts, errors,
  -- and one graph lane. Purple carries the git chrome's structure --
  -- section headers, branches, popup keys, and the cursor hunk/diff
  -- header fill -- matching its role for functions in code.
  link("NeogitNormal", "Normal")
  link("NeogitNormalFloat", "NormalFloat")
  link("NeogitFloatBorder", "FloatBorder")
  hl("NeogitFloatHeader", { fg = p.purple, bg = p.bg_float, bold = bold })
  hl("NeogitFloatHeaderHighlight", { fg = p.purple, bg = p.bg_visual, bold = bold })
  hl("NeogitSignColumn", { fg = none, bg = none })
  link("NeogitCursorLine", "CursorLine")
  link("NeogitCursorLineNr", "CursorLineNr")
  link("NeogitWinSeparator", "WinSeparator")
  hl("NeogitFold", { fg = none, bg = none })
  hl("NeogitFoldColumn", { fg = none, bg = none })
  link("NeogitSubtleText", "Comment")
  hl("NeogitActiveItem", { fg = p.fg, bg = p.bg_search, bold = bold })

  hl("NeogitSectionHeader", { fg = p.purple, bold = bold })
  hl("NeogitSectionHeaderCount", { fg = p.blue })
  for _, name in ipairs({
    "NeogitUntrackedfiles",
    "NeogitUnstagedchanges",
    "NeogitStagedchanges",
    "NeogitStashes",
    "NeogitUnmergedchanges",
    "NeogitUnpulledchanges",
    "NeogitUnpushedchanges",
    "NeogitRecentcommits",
    "NeogitMerging",
    "NeogitBisecting",
    "NeogitRebasing",
    "NeogitPicking",
    "NeogitReverting",
  }) do
    link(name, "NeogitSectionHeader")
  end
  hl("NeogitStatusHEAD", { fg = p.blue, bold = bold })
  link("NeogitObjectId", "Comment")
  link("NeogitStash", "Comment")
  link("NeogitRebaseDone", "Comment")
  hl("NeogitBranch", { fg = p.purple, bold = bold })
  hl("NeogitBranchHead", { fg = p.purple, bold = bold, underline = true })
  hl("NeogitRemote", { fg = p.cyan, bold = bold })
  hl("NeogitUnmergedInto", { fg = p.cyan, bold = bold })
  hl("NeogitUnpushedTo", { fg = p.cyan, bold = bold })
  hl("NeogitUnpulledFrom", { fg = p.cyan, bold = bold })
  hl("NeogitTagName", { fg = p.yellow, bold = bold })
  hl("NeogitTagDistance", { fg = p.orange })
  hl("NeogitFilePath", { fg = p.blue, italic = italic_comment })

  -- Change-type words: semantic colours, bold without italic.
  hl("NeogitChangeModified", { fg = p.yellow, bold = bold })
  hl("NeogitChangeAdded", { fg = p.green, bold = bold })
  hl("NeogitChangeNewFile", { fg = p.green, bold = bold })
  hl("NeogitChangeDeleted", { fg = p.red, bold = bold })
  hl("NeogitChangeRenamed", { fg = p.purple, bold = bold })
  hl("NeogitChangeCopied", { fg = p.cyan, bold = bold })
  hl("NeogitChangeUpdated", { fg = p.orange, bold = bold })
  hl("NeogitChangeUnmerged", { fg = "#9c5202", bg = "#f7ecd2", bold = bold })
  for _, suffix in ipairs({ "staged", "unstaged", "untracked" }) do
    link("NeogitChangeM" .. suffix, "NeogitChangeModified")
    link("NeogitChangeA" .. suffix, "NeogitChangeAdded")
    link("NeogitChangeN" .. suffix, "NeogitChangeNewFile")
    link("NeogitChangeD" .. suffix, "NeogitChangeDeleted")
    link("NeogitChangeR" .. suffix, "NeogitChangeRenamed")
    link("NeogitChangeC" .. suffix, "NeogitChangeCopied")
    link("NeogitChangeU" .. suffix, "NeogitChangeUpdated")
    link("NeogitChangeT" .. suffix, "NeogitChangeUpdated")
    for _, code in ipairs({ "DD", "UU", "AA", "DU", "UD", "AU", "UA" }) do
      link("NeogitChange" .. code .. suffix, "NeogitChangeUnmerged")
    end
    hl("NeogitChangeUntracked" .. suffix, { fg = p.light_grey, italic = italic_comment })
  end

  -- Diff: plum text on tint washes (as in the editor Diff* groups); the
  -- word-level inline spans get a stronger tint instead of a dark block.
  hl("NeogitDiffContext", { fg = p.fg })
  hl("NeogitDiffContextHighlight", { fg = p.fg, bg = p.bg1 })
  hl("NeogitDiffContextCursor", { fg = p.fg, bg = p.bg1 })
  hl("NeogitDiffAdd", { fg = p.fg, bg = p.bg_green })
  hl("NeogitDiffAddHighlight", { fg = p.fg, bg = p.bg_green, bold = bold })
  hl("NeogitDiffAddCursor", { fg = "#3d5c1a", bg = "#d2e8b6", bold = bold })
  -- Keep deletions distinct from the warm background of the focused hunk.
  hl("NeogitDiffDelete", { fg = p.fg, bg = "#fad8df" })
  hl("NeogitDiffDeleteHighlight", { fg = p.fg, bg = "#fad8df", bold = bold })
  hl("NeogitDiffDeleteCursor", { fg = p.fg, bg = "#f6c4d1", bold = bold })
  hl("NeogitDiffAddInline", { fg = p.fg, bg = "#b8d992", bold = bold })
  hl("NeogitDiffDeleteInline", { fg = p.fg, bg = "#efa8c0", bold = bold })
  hl("NeogitDiffAdditions", { fg = p.green, bold = bold })
  hl("NeogitDiffDeletions", { fg = p.red, bold = bold })
  hl("NeogitHunkHeader", { fg = p.yellow, bg = p.bg_blue, bold = bold })
  link("NeogitHunkHeaderHighlight", "NeogitHunkHeader")
  link("NeogitHunkHeaderCursor", "NeogitHunkHeader")
  hl("NeogitHunkMergeHeader", { fg = p.fg, bg = "#f7ecd2", bold = bold })
  hl("NeogitHunkMergeHeaderHighlight", { fg = p.bg0, bg = p.orange, bold = bold })
  hl("NeogitHunkMergeHeaderCursor", { fg = p.bg0, bg = p.orange, bold = bold })
  hl("NeogitDiffHeader", { fg = p.fg, bg = p.bg1, bold = bold })
  hl("NeogitDiffHeaderHighlight", { fg = p.bg0, bg = p.purple, bold = bold })
  hl("NeogitCommitViewHeader", { fg = p.fg, bg = p.bg_blue, bold = bold })
  hl("NeogitCommitViewDescription", { fg = p.fg })

  -- Graph lanes: distinct hues from the palette, no near-black "white".
  local graph = {
    Red = p.red,
    Orange = p.orange,
    Yellow = p.yellow,
    Green = p.green,
    Cyan = p.cyan,
    Blue = p.blue,
    Purple = p.purple,
    White = p.fg,
    Gray = p.light_grey,
  }
  for name, color in pairs(graph) do
    hl("NeogitGraph" .. name, { fg = color })
    hl("NeogitGraphBold" .. name, { fg = color, bold = bold })
  end
  hl("NeogitGraphAuthor", { fg = p.orange })

  hl("NeogitSignatureGood", { fg = p.green })
  hl("NeogitSignatureBad", { fg = p.red, bold = bold })
  hl("NeogitSignatureMissing", { fg = p.yellow })
  link("NeogitSignatureNone", "NeogitSubtleText")
  hl("NeogitSignatureGoodUnknown", { fg = p.cyan })
  hl("NeogitSignatureGoodExpired", { fg = p.orange })
  hl("NeogitSignatureGoodExpiredKey", { fg = p.yellow })
  hl("NeogitSignatureGoodRevokedKey", { fg = p.red })

  -- Popups
  hl("NeogitPopupSectionTitle", { fg = p.purple, bold = bold })
  hl("NeogitPopupBranchName", { fg = p.purple, bold = bold })
  hl("NeogitPopupBold", { fg = p.fg, bold = bold })
  for _, kind in ipairs({ "Switch", "Option", "Config", "Action" }) do
    hl("NeogitPopup" .. kind .. "Key", { fg = p.purple })
    link("NeogitPopup" .. kind .. "Disabled", "NeogitSubtleText")
    if kind ~= "Action" then
      hl("NeogitPopup" .. kind .. "Enabled", { fg = p.green, bold = bold })
    end
  end
  link("NeogitCommandText", "NeogitSubtleText")
  link("NeogitCommandTime", "NeogitSubtleText")
  hl("NeogitCommandCodeNormal", { fg = p.gold })
  hl("NeogitCommandCodeError", { fg = p.red })

  -- diffview.nvim (status letters resolve via diffAdded & friends above)
  hl("DiffviewFilePanelTitle", { fg = p.purple, bold = bold })
  link("DiffviewFilePanelRootPath", "DiffviewFilePanelTitle")
  hl("DiffviewFilePanelCounter", { fg = p.blue, bold = bold })
  hl("DiffviewFilePanelSelected", { fg = p.fg, bg = p.bg_visual, bold = bold })
  hl("DiffviewFilePanelConflicts", { fg = p.orange, bold = bold })
  hl("DiffviewPrimary", { fg = p.purple })
  hl("DiffviewSecondary", { fg = p.blue })
  hl("DiffviewReference", { fg = p.purple, bold = bold })
  hl("DiffviewReflogSelector", { fg = p.orange })
  hl("DiffviewHash", { fg = p.blue })

  -- Terminal colors ----------------------------------------------------------
  -- pinkmare maps black->fg(cream) and white->grey for its dark background;
  -- on cream paper the roles invert.
  local term = {
    [0] = p.fg,
    [1] = p.red,
    [2] = p.green,
    [3] = p.yellow,
    [4] = p.blue,
    [5] = p.purple,
    [6] = p.cyan,
    [7] = p.term_white,
    [8] = p.grey,
    [9] = p.bg_red,
    [10] = p.term_green,
    [11] = p.term_yellow,
    [12] = p.term_blue,
    [13] = p.term_purple,
    [14] = p.term_cyan,
    [15] = p.bg_float,
  }
  for i = 0, 15 do
    vim.g["terminal_color_" .. i] = term[i]
  end
end

M.load()
