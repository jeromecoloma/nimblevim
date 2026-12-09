local M = {}

local function set_indent(width, old)
  vim.go.shiftwidth, vim.go.tabstop, vim.go.softtabstop = width, width, width
  -- Open files that still have the old width follow; a file type or .editorconfig that set its own keeps it.
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local bo = vim.bo[buf]
    if old and vim.api.nvim_buf_is_loaded(buf) and bo.buftype == "" and bo.shiftwidth == old and bo.tabstop == old then
      bo.shiftwidth, bo.tabstop, bo.softtabstop = width, width, width
    end
  end
end

-- Options that belong to no module, saved in nimble.json under settings.core.
M.settings = {
  indent_width = {
    label = "Indent width",
    desc = "Spaces per indent; some file types set their own",
    choices = { 2, 4 },
    default = 2,
    apply = function(width)
      set_indent(width, vim.go.shiftwidth)
    end,
  },
  gutter_fit = {
    label = "Gutter fits its icons",
    desc = "The gutter's 2 icon cells only while a file has a problem or a test mark",
    default = true,
    apply = function(on)
      require("nimblevim.ui.gutter").set_fit(on)
    end,
  },
  theme = {
    label = "Colour theme",
    desc = "Nimble, or tokyonight with your tweaks (downloaded when chosen)",
    choices = { "nimble", "tokyonight" },
    default = "nimble",
    apply = function(name)
      require("nimblevim.theme").use(name)
    end,
  },
}

function M.get(key)
  local def = M.settings[key]
  local saved = vim.tbl_get(require("nimblevim.state").read(), "settings", "core", key)
  if saved == nil or (def.choices and not vim.list_contains(def.choices, saved)) then
    return def.default
  end
  return saved
end

-- Without a clipboard tool (Linux with no xclip or wl-copy) every yank would end in an error.
-- has("clipboard") would answer, but it loads the provider at start, and then the REPL restart
-- (tools.repl) hangs Neovim. So the tools Neovim looks for are checked here.
local function clipboard_tool()
  if vim.fn.has("mac") == 1 or vim.g.clipboard ~= nil or vim.env.TMUX then
    return true
  end
  for _, exe in ipairs({ "wl-copy", "xclip", "xsel", "lemonade", "doitclient", "win32yank.exe", "termux-clipboard-set" }) do
    if vim.fn.executable(exe) == 1 then
      return true
    end
  end
  return false
end

-- The change mark of a line from gitsigns' sign extmarks, the unstaged change first. The column
-- draws it itself, so 'signcolumn' stays off and the gutter keeps its width.
local sign_ns = {}
local function change_mark(buf, lnum)
  for _, name in ipairs({ "gitsigns_signs_", "gitsigns_signs_staged" }) do
    sign_ns[name] = sign_ns[name] or vim.api.nvim_get_namespaces()[name]
    local ns = sign_ns[name]
    if ns then
      local marks = vim.api.nvim_buf_get_extmarks(buf, ns, { lnum - 1, 0 }, { lnum - 1, -1 }, { details = true })
      for _, m in ipairs(marks) do
        local text = m[4].sign_text
        if text and text:match("%S") then
          return vim.fn.strcharpart(vim.trim(text), 0, 1), m[4].sign_hl_group
        end
      end
    end
  end
end

-- The icon of the worst problem on a line, from vim.diagnostic's sign extmarks, so the signs
-- option and a namespace's own config still decide what shows.
local SIGNS = { DiagnosticSignError = 1, DiagnosticSignWarn = 2, DiagnosticSignInfo = 3, DiagnosticSignHint = 4 }
local function diagnostic_mark(buf, lnum)
  local worst
  local first, last = { lnum - 1, 0 }, { lnum - 1, -1 }
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, first, last, { details = true, type = "sign" })) do
    local severity = SIGNS[m[4].sign_hl_group]
    if severity and (not worst or severity < worst) then
      worst = severity
    end
  end
  return worst and require("nimblevim.ui.icons").diagnostic(worst)
end

-- The test runner's pass or fail on a test's first line, from its sign extmarks (ui/tests.lua).
local function test_mark(buf, lnum)
  local ns = vim.api.nvim_get_namespaces()["nimblevim.tests.signs"]
  local m = ns and vim.api.nvim_buf_get_extmarks(buf, ns, { lnum - 1, 0 }, { lnum - 1, -1 }, { details = true })[1]
  return m and { glyph = vim.trim(m[4].sign_text), hl = m[4].sign_hl_group }
end

local function as_is(group)
  return group
end

-- The gutter, 10 cells: the problem's icon (or else a test's pass or fail) and a space, the number
-- right-aligned in 4, a space, the change mark, the rule and a space (ui/gutter.lua); a number of
-- five digits or more shows without the icon. Without the icon cells (the gutter_fit setting, while
-- the file has no mark for them) 8: the same from the number on. The cursor line shows its own number; in the window
-- with the band (the current one, or the file's while a sidebar or a float has focus) it is the
-- leaf number on the band. A group with no background takes the band from CursorLineNr, the base of
-- the cursor line.
function M.statuscolumn()
  local win = vim.g.statusline_winid
  local wo = vim.wo[win]
  if not (wo.number or wo.relativenumber) then
    return "%C%s"
  end
  local gutter = require("nimblevim.ui.gutter")
  if vim.v.virtnum ~= 0 then
    return gutter.blank(vim.v.virtnum > 0 and vim.v.relnum == 0 and wo.cursorline, win)
  end
  local lnum, rel = vim.v.lnum, vim.v.relnum
  local num, hl
  if rel == 0 then
    num = wo.number and lnum or 0
    hl = wo.cursorline and "CursorLineNr" or "LineNr"
  else
    num = wo.relativenumber and rel or lnum
    hl = lnum < vim.api.nvim_win_get_cursor(win)[1] and "LineNrAbove" or "LineNrBelow"
  end
  -- Off the band, each group on the gutter's own shade (ui/gutter.lua).
  local band = hl == "CursorLineNr"
  local on = band and as_is or gutter.hl
  hl = on(hl)
  local buf = vim.api.nvim_win_get_buf(win)
  local mark, mark_hl = change_mark(buf, lnum)
  mark = mark and ("%#" .. on(mark_hl) .. "#" .. mark:gsub("%%", "%%%%") .. "%#" .. hl .. "#") or " "
  local tail = gutter.tail(band)
  if not gutter.icons(win) then
    return ("%%#%s#%4d %s%s"):format(hl, num, mark, tail)
  end
  local sign = num < 10000 and (diagnostic_mark(buf, lnum) or test_mark(buf, lnum))
  if sign then
    return ("%%#%s#%s %%#%s#%4d %s%s"):format(on(sign.hl), sign.glyph, hl, num, mark, tail)
  end
  return ("%%#%s#%6d %s%s"):format(hl, num, mark, tail)
end

function M.setup()
  local opt = vim.opt
  local state = vim.fn.stdpath("state")

  opt.cmdheight = 0
  local indent = M.get("indent_width")
  opt.shiftwidth = indent
  opt.tabstop = indent
  opt.softtabstop = indent
  opt.expandtab = true
  opt.smartindent = true
  opt.number = true
  opt.relativenumber = true
  opt.cursorline = true
  opt.statuscolumn = "%!v:lua.require'nimblevim.config.options'.statuscolumn()"
  opt.title = true
  opt.titlestring = "%f // nvim"
  opt.termguicolors = true
  -- Inside tmux a synchronized redraw leaves the cursor showing wherever Neovim is drawing: for a
  -- moment the block sits in the number column, rows away. Without it Neovim hides the cursor
  -- while it draws.
  if vim.env.TMUX then
    opt.termsync = false
  end
  opt.spell = false
  opt.ignorecase = true
  opt.smartcase = true
  opt.wrap = false
  opt.breakindent = true
  opt.linebreak = true

  opt.virtualedit = "block"
  opt.inccommand = "split"

  opt.list = true
  opt.listchars = { tab = "▸ ", trail = "·" }
  -- A blank band of the bar colour between windows (WinSeparator), junctions included.
  opt.fillchars:append({
    eob = " ",
    vert = " ",
    horiz = " ",
    horizup = " ",
    horizdown = " ",
    vertleft = " ",
    vertright = " ",
    verthoriz = " ",
    -- The filler of a diff hatched, as in the diff viewer.
    diff = "╱",
  })
  opt.mouse = "a"
  opt.mousemoveevent = true
  opt.splitbelow = true
  opt.splitright = true
  opt.scrolloff = 8
  opt.sidescrolloff = 8
  if clipboard_tool() then
    opt.clipboard = "unnamedplus"
  end
  opt.confirm = true
  opt.undofile = true
  opt.undodir = state .. "/undo//"
  opt.backup = true
  opt.backupdir = state .. "/backup//"
  vim.fn.mkdir(state .. "/backup", "p")
  opt.autoread = true
  -- S: the search count is drawn at the end of the line (ui/search_count.lua).
  opt.shortmess:append({ I = true, S = true })
  opt.wildmode = "longest:full,full"
  opt.completeopt = "menuone,longest,preview"
  -- The change mark is drawn by the gutter (statuscolumn).
  opt.signcolumn = "no"
  opt.showmode = false
  opt.redrawtime = 10000
  opt.exrc = true
  opt.secure = true
  -- One bar at the top (ui/bar.lua sets 'tabline'), no status line at the bottom. A window with
  -- another below it still gets a status line: a blank band.
  opt.laststatus = 0
  opt.statusline = " "

  require("nimblevim.theme").setup()
  require("nimblevim.ui.band").setup()
  require("nimblevim.ui.gutter").setup()
  require("nimblevim.ui.search_count").setup()

  require("nimblevim.ui.diagnostic_line").setup()
  local icons = require("nimblevim.ui.icons")
  local severity = vim.diagnostic.severity
  vim.diagnostic.config({
    -- The problem on the cursor's line after the code (ui/diagnostic_line.lua).
    virtual_text = false,
    nimble_line = true,
    signs = {
      text = {
        [severity.ERROR] = icons.diagnostic(severity.ERROR).glyph,
        [severity.WARN] = icons.diagnostic(severity.WARN).glyph,
        [severity.INFO] = icons.diagnostic(severity.INFO).glyph,
        [severity.HINT] = icons.diagnostic(severity.HINT).glyph,
      },
    },
  })

  require("nimblevim.config.filetypes").setup()

  local mac = vim.fn.has("mac") == 1
  vim.api.nvim_create_user_command("Rfinder", function()
    local path = vim.api.nvim_buf_get_name(0)
    if path == "" then
      return
    end
    if mac then
      vim.system({ "open", "-R", path })
    else
      local _, err = vim.ui.open(vim.fs.dirname(path))
      if err then
        vim.notify("Nimble Vim: " .. err, vim.log.levels.WARN)
      end
    end
  end, { desc = mac and "Reveal the current file in Finder" or "Open the current file's folder" })
end

return M
