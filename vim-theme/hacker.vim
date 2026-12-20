" hacker.vim - green-on-black CRT theme for Vim/Neovim
" A self-contained colorscheme: no plugins, no external dependencies.
" Uses Neovim's nvim_set_hl() API with true-color (#rrggbb) so the
" green-on-black phosphor look renders correctly in the terminal.
"
" Install: copy this file to:
"   ~/.config/nvim/colors/hacker.vim      (Neovim)
"   ~/.vim/colors/hacker.vim              (Vim)
" Then in your vimrc / init.vim / init.lua run: colorscheme hacker

if !has('nvim')
  " Fall back to Vim legacy colorscheme for plain Vim (no true-color API)
  command! - argb -range TryHacker VIMCommand <line1>,<line2>execute 'hi! Normal guifg=#c7f9cc guibg=#0a0f0a' | execute 'hi! Cursor guibg=#00ff9c' | quit
  TryHacker
  finish
endif

lua << EOF
local colors = {
  bg      = "#0a0f0a",
  bg_alt  = "#101a12",
  fg      = "#c7f9cc",
  dim     = "#4f7a5a",
  green   = "#00ff9c",
  lime    = "#9cff57",
  amber   = "#ffcc66",
  cyan    = "#6cf0ff",
  red     = "#ff5f5f",
  white   = "#ffffff",
}

local function hl(group, def)
  if def.link then
    vim.cmd("hi! link " .. group .. " " .. def.link)
    return
  end

  local cmd = "hi! " .. group
  if def.bg then cmd = cmd .. " guibg=" .. def.bg end
  if def.fg then cmd = cmd .. " guifg=" .. def.fg end
  if def.guisp then cmd = cmd .. " guisp=" .. def.guisp end
  if def.ctermfg then cmd = cmd .. " ctermfg=" .. def.ctermfg end
  if def.ctermbg then cmd = cmd .. " ctermbg=" .. def.ctermbg end
  if def.gui then cmd = cmd .. " gui=" .. def.gui end
  if def.cterm then cmd = cmd .. " cterm=" .. def.cterm end
  vim.cmd(cmd)
end

local c = colors
hl("Normal",      { bg = c.bg, fg = c.fg })
hl("Cursor",      { bg = c.bg, fg = c.green, gui = "NONE" })
hl("lCursor",     { bg = c.bg, fg = c.green, gui = "NONE" })
hl("CursorLine",  { bg = c.bg_alt })
hl("CursorColumn",{ bg = c.bg_alt })
hl("CursorLineNr",{ fg = c.green, bg = c.bg_alt, gui = "bold", cterm = "bold" })
hl("LineNr",      { fg = "#2f5c3c" })
hl("SignColumn",  { fg = "#2f5c3c", bg = c.bg })
hl("ColorColumn", { bg = c.bg_alt })
hl("VertSplit",   { fg = "#1f3a28", bg = c.bg })
hl("WinSeparator",{ fg = "#1f3a28", bg = c.bg })
hl("Folded",      { fg = c.dim, bg = c.bg_alt })
hl("FoldColumn",  { fg = "#2f5c3c", bg = c.bg })
hl("NonText",     { fg = "#1f3a28" })
hl("EndOfBuffer", { fg = c.bg })
hl("SpecialKey",  { fg = "#2f5c3c" })
hl("Whitespace",  { fg = "#1f3a28" })
hl("Conceal",     { fg = c.dim, bg = c.bg, gui = "NONE" })

hl("StatusLine",    { fg = c.bg, bg = c.green, gui = "bold", cterm = "bold" })
hl("StatusLineNC",  { fg = c.dim, bg = c.bg_alt })
hl("HackerBanner",  { fg = c.green, bg = c.bg, gui = "bold", cterm = "bold" })
hl("HackerBannerFill",{ fg = "#1f3a28", bg = c.bg })
hl("TabLine",       { fg = c.dim, bg = c.bg })
hl("TabLineFill",   { fg = c.bg, bg = c.bg })
hl("TabLineSel",    { fg = c.bg, bg = c.green, gui = "bold", cterm = "bold" })
hl("Pmenu",         { fg = c.fg, bg = c.bg_alt })
hl("PmenuSel",      { fg = c.bg, bg = c.green, gui = "bold", cterm = "bold" })
hl("PmenuSbar",     { bg = c.bg_alt })
hl("PmenuThumb",    { bg = "#2f5c3c" })
hl("WildMenu",      { fg = c.bg, bg = c.green, gui = "bold", cterm = "bold" })

hl("Search",        { fg = c.bg, bg = c.green })
hl("IncSearch",     { fg = c.bg, bg = c.amber, gui = "bold", cterm = "bold" })
hl("CurSearch",     { fg = c.bg, bg = c.lime, gui = "bold", cterm = "bold" })
hl("Visual",        { bg = "#10421f" })
hl("VisualNOS",     { bg = "#10421f" })
hl("MatchParen",    { fg = c.amber, bg = c.bg_alt, gui = "bold,underline", cterm = "bold,underline" })

hl("ErrorMsg",      { fg = c.red, gui = "bold", cterm = "bold" })
hl("WarningMsg",    { fg = c.amber })
hl("MoreMsg",       { fg = "#7ee787" })
hl("Question",      { fg = c.cyan })
hl("ModeMsg",       { fg = c.green, gui = "bold", cterm = "bold" })
hl("Directory",     { fg = c.cyan, gui = "bold", cterm = "bold" })
hl("Title",         { fg = c.green, gui = "bold", cterm = "bold" })
hl("Error",         { fg = c.red })

hl("DiffAdd",       { fg = c.lime, bg = "#0d2a14" })
hl("DiffChange",    { fg = c.amber, bg = "#2a2410" })
hl("DiffDelete",    { fg = c.red, bg = "#2a0d0d" })
hl("DiffText",      { fg = c.bg, bg = c.amber, gui = "bold", cterm = "bold" })
hl("diffAdded",     { fg = c.lime })
hl("diffRemoved",   { fg = c.red })
hl("diffChanged",   { fg = c.amber })
hl("diffFile",      { fg = c.cyan })
hl("diffLine",      { fg = c.dim })

hl("Comment",       { fg = c.dim, gui = "italic", cterm = "italic" })
hl("Constant",      { fg = c.amber })
hl("String",        { fg = "#7ee787" })
hl("Character",     { fg = "#7ee787" })
hl("Number",        { fg = c.amber })
hl("Float",         { fg = c.amber })
hl("Boolean",       { fg = c.amber, gui = "bold", cterm = "bold" })
hl("Identifier",    { fg = "#d4ffd8" })
hl("Function",      { fg = c.lime, gui = "bold", cterm = "bold" })
hl("Statement",     { fg = c.green, gui = "bold", cterm = "bold" })
hl("Conditional",   { fg = c.green, gui = "bold", cterm = "bold" })
hl("Repeat",        { fg = c.green, gui = "bold", cterm = "bold" })
hl("Label",         { fg = c.green, gui = "bold", cterm = "bold" })
hl("Operator",      { fg = c.cyan })
hl("Keyword",       { fg = c.green, gui = "bold", cterm = "bold" })
hl("Exception",     { fg = c.red, gui = "bold", cterm = "bold" })
hl("PreProc",       { fg = c.cyan })
hl("Include",       { fg = c.cyan })
hl("Define",        { fg = c.cyan })
hl("Macro",         { fg = c.cyan })
hl("PreCondit",     { fg = c.cyan })
hl("Type",          { fg = "#5fffd7", gui = "bold", cterm = "bold" })
hl("StorageClass",  { fg = "#5fffd7" })
hl("Structure",     { fg = "#5fffd7" })
hl("Typedef",       { fg = "#5fffd7" })
hl("Special",       { fg = c.cyan })
hl("SpecialChar",   { fg = c.cyan })
hl("Tag",           { fg = c.lime })
hl("Delimiter",     { fg = c.dim })
hl("SpecialComment",{ fg = c.cyan, gui = "italic", cterm = "italic" })
hl("Debug",         { fg = c.red })
hl("Underlined",    { fg = c.cyan, gui = "underline", cterm = "underline" })
hl("Ignore",        { fg = c.bg })
hl("Todo",          { fg = c.bg, bg = c.amber, gui = "bold", cterm = "bold" })
hl("SpellBad",      { guisp = c.red, gui = "undercurl", cterm = "undercurl" })
hl("SpellCap",      { guisp = c.amber, gui = "undercurl", cterm = "undercurl" })
hl("SpellRare",     { guisp = c.cyan, gui = "undercurl", cterm = "undercurl" })
hl("SpellLocal",    { guisp = c.green, gui = "undercurl", cterm = "undercurl" })
hl("DiagnosticError", { fg = c.red })
hl("DiagnosticWarn",  { fg = c.amber })
hl("DiagnosticInfo",  { fg = c.cyan })
hl("DiagnosticHint",  { fg = c.dim })
hl("QuickFixLine",  { link = "Search" })
hl("qfLineNr",      { link = "LineNr" })
hl("StatusLineTerm",    { link = "StatusLine" })
hl("StatusLineTermNC",  { link = "StatusLineNC" })
hl("Terminal",      { link = "Normal" })
hl("NormalFloat",   { link = "Pmenu" })
hl("FloatBorder",   { link = "VertSplit" })
hl("FloatTitle",    { link = "Title" })
hl("htmlTag",       { link = "Tag" })
hl("htmlEndTag",    { link = "Tag" })
hl("markdownH1",    { link = "Title" })
hl("markdownH2",    { link = "Title" })
hl("markdownH3",    { link = "Title" })
EOF

let g:colors_name = 'hacker'
