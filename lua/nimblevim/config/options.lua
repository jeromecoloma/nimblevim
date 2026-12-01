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

-- The number column: as Neovim draws it, but the current line's number lines up on the right with
-- the others and takes CursorLineNr.
function M.statuscolumn()
  local win = vim.g.statusline_winid
  local wo = vim.wo[win]
  if not (wo.number or wo.relativenumber) or vim.v.virtnum ~= 0 then
    return "%C%s"
  end
  local lnum, rel = vim.v.lnum, vim.v.relnum
  if rel == 0 then
    return "%C%s%=%#CursorLineNr#" .. (wo.number and lnum or 0) .. " "
  end
  local hl = lnum < vim.api.nvim_win_get_cursor(win)[1] and "LineNrAbove" or "LineNrBelow"
  return "%C%s%=%#" .. hl .. "#" .. (wo.relativenumber and rel or lnum) .. " "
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
  opt.fillchars:append({ eob = " " })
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
  opt.shortmess:append({ I = true })
  opt.wildmode = "longest:full,full"
  opt.completeopt = "menuone,longest,preview"
  opt.signcolumn = "yes:2"
  opt.showmode = false
  opt.redrawtime = 10000
  opt.exrc = true
  opt.secure = true
  opt.laststatus = 3

  require("nimblevim.theme").setup()

  local severity = vim.diagnostic.severity
  vim.diagnostic.config({
    -- The problem's text after the cursor's line only, four cells after the code (the first is the
    -- cell past the end of the line).
    virtual_text = { current_line = true, spacing = 2, prefix = "" },
    signs = {
      text = {
        [severity.ERROR] = "",
        [severity.WARN] = "",
        [severity.INFO] = "",
        [severity.HINT] = "",
      },
    },
  })

  vim.filetype.add({ pattern = { ["%.env.*"] = "conf" } })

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
