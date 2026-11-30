local M = {}

function M.setup()
  local opt = vim.opt
  local state = vim.fn.stdpath("state")

  opt.cmdheight = 0
  opt.shiftwidth = 2
  opt.tabstop = 2
  opt.softtabstop = 2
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
