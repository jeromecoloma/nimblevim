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
  opt.title = true
  opt.titlestring = "%f // nvim"
  opt.termguicolors = true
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
  opt.clipboard = "unnamedplus"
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

  vim.diagnostic.config({ virtual_text = false })

  vim.filetype.add({ pattern = { ["%.env.*"] = "conf" } })

  vim.api.nvim_create_user_command("Rfinder", function()
    local path = vim.api.nvim_buf_get_name(0)
    if path ~= "" then
      vim.system({ "open", "-R", path })
    end
  end, { desc = "Reveal the current file in Finder" })
end

return M
