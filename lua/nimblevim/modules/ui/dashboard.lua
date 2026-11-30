-- The start screen's header. Step 5 swaps in the Nimble leaf here.
local HEADER = [[
███╗   ██╗██╗███╗   ███╗██████╗ ██╗     ███████╗
████╗  ██║██║████╗ ████║██╔══██╗██║     ██╔════╝
██╔██╗ ██║██║██╔████╔██║██████╔╝██║     █████╗
██║╚██╗██║██║██║╚██╔╝██║██╔══██╗██║     ██╔══╝
██║ ╚████║██║██║ ╚═╝ ██║██████╔╝███████╗███████╗
╚═╝  ╚═══╝╚═╝╚═╝     ╚═╝╚═════╝ ╚══════╝╚══════╝]]

-- A plugin first listed after startup (this module switched on live) loads at once. It shows no
-- start screen then, only :Alpha.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

local function running(id)
  return require("nimblevim.modules").running(id)
end

-- Buttons for what the other modules bring, so none points at a module that is off.
local function buttons(dashboard)
  local list = {}
  local function add(key, icon, text, rhs)
    list[#list + 1] = dashboard.button(key, icon .. "  " .. text, rhs)
  end
  if running("editor.finder") then
    add("f", "", "Find files", "<cmd>lua require('nimblevim.util.finder').files()<cr>")
    add("r", "", "Recent files", "<cmd>lua require('nimblevim.util.finder').recent()<cr>")
  end
  add("n", "", "New file", "<cmd>ene <BAR> startinsert<cr>")
  if running("editor.terminal") then
    add("t", "", "Terminal", "<cmd>FloatermToggle<cr>")
  end
  local session = running("editor.session") and require("nimblevim.modules").get("editor.session")
  if session and session.saved() then
    add("s", "", "Restore session", "<cmd>NimbleSession<cr>")
  end
  add("q", "", "Quit", "<cmd>qa<cr>")
  for _, button in ipairs(list) do
    button.opts.hl = "AlphaButtons"
    button.opts.hl_shortcut = "AlphaShortcut"
  end
  return list
end

local function opts()
  local dashboard = require("alpha.themes.dashboard")
  dashboard.section.header.val = vim.split(HEADER, "\n")
  dashboard.section.header.opts.hl = "AlphaHeader"
  dashboard.section.buttons.val = function()
    return buttons(dashboard)
  end
  dashboard.section.buttons.opts.hl = "AlphaButtons"
  dashboard.section.footer.opts.hl = "AlphaFooter"
  dashboard.opts.layout[1].val = function()
    return math.max(1, math.min(8, math.floor((vim.o.lines - 24) / 2)))
  end
  return dashboard
end

local function config(_, dashboard)
  -- Close lazy.nvim's install window and show it again once the start screen is up.
  if vim.o.filetype == "lazy" then
    vim.cmd.close()
    vim.api.nvim_create_autocmd("User", {
      once = true,
      pattern = "AlphaReady",
      callback = function()
        require("lazy").show()
      end,
    })
  end

  -- After a restart from the panel the open files come back, so there is no start screen.
  dashboard.opts.opts = dashboard.opts.opts or {}
  dashboard.opts.opts.autostart = not vim.g.nimblevim_resuming
  require("alpha").setup(dashboard.opts)

  local function footer()
    local stats = require("lazy").stats()
    local ms = math.floor(stats.startuptime * 100 + 0.5) / 100
    dashboard.section.footer.val = ("⚡ Neovim loaded %d/%d plugins in %sms"):format(stats.loaded, stats.count, ms)
    pcall(vim.cmd.AlphaRedraw)
  end
  if require("lazy").stats().startuptime > 0 then
    footer()
  else
    vim.api.nvim_create_autocmd("User", { once = true, pattern = "LazyVimStarted", callback = footer })
  end
end

return {
  id = "ui.dashboard",
  name = "Start screen",
  group = "Look",
  default = true,
  plugins = function()
    return {
      now_if_live({
        "goolord/alpha-nvim",
        event = "VimEnter",
        opts = opts,
        config = config,
      }),
    }
  end,
}
