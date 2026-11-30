local leaf = require("nimblevim.theme.leaf")

local registered = false
local function colours()
  if registered then
    return
  end
  registered = true
  -- Under tokyonight the leaf takes its start-screen colours. A default link comes back after
  -- every :colorscheme.
  vim.api.nvim_set_hl(0, "NimbleDashboardLeaf", { link = "AlphaHeader", default = true })
  vim.api.nvim_set_hl(0, "NimbleDashboardName", { link = "Title", default = true })
  require("nimblevim.theme").add(function(p)
    return {
      NimbleDashboardLeaf = { fg = p.leaf },
      NimbleDashboardName = { fg = p.fg_bright, bold = true },
      AlphaHeader = "NimbleDashboardLeaf",
      AlphaButtons = { fg = p.fg },
      AlphaShortcut = { fg = p.type, bold = true },
      AlphaFooter = { fg = p.muted },
    }
  end)
end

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

local function alpha_win()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "alpha" then
      return win
    end
  end
  return 0
end

-- The lines under the header: a gap of 2, the buttons (each followed by `spacing` blank lines),
-- the footer.
local function below(dashboard, spacing)
  return 2 + (1 + spacing) * #buttons(dashboard) + 1
end

-- The biggest leaf that fits above the buttons and footer, with the name under it, else the name
-- alone; the blank lines between the buttons go first when that makes room for a leaf. Returns the
-- header and the spacing of the buttons.
local function fit(dashboard)
  local win = alpha_win()
  local height, width = vim.api.nvim_win_get_height(win), vim.api.nvim_win_get_width(win)
  for _, spacing in ipairs({ 1, 0 }) do
    local room = height - 1 - below(dashboard, spacing)
    for _, art in ipairs({ leaf.full, leaf.small }) do
      local lines = vim.split(art, "\n")
      local cols = vim.iter(lines):fold(0, function(n, l)
        return math.max(n, vim.fn.strdisplaywidth(l))
      end)
      if #lines + 1 <= room and cols <= width then
        if #lines + 2 <= room then
          lines[#lines + 1] = ""
        end
        lines[#lines + 1] = (" "):rep(math.floor((cols - #leaf.name) / 2)) .. leaf.name
        return lines, spacing
      end
    end
  end
  return { leaf.name }, 1
end

local function header(dashboard)
  local lines, spacing = fit(dashboard)
  dashboard.section.buttons.opts.spacing = spacing
  return lines, spacing
end

local function opts()
  colours()
  local dashboard = require("alpha.themes.dashboard")
  dashboard.section.header.val = function()
    local lines = header(dashboard)
    local hl = {}
    for i = 1, #lines do
      hl[i] = { { i == #lines and "NimbleDashboardName" or "NimbleDashboardLeaf", 0, -1 } }
    end
    dashboard.section.header.opts.hl = hl
    return lines
  end
  dashboard.section.buttons.val = function()
    return buttons(dashboard)
  end
  dashboard.section.buttons.opts.hl = "AlphaButtons"
  dashboard.section.footer.opts.hl = "AlphaFooter"
  dashboard.opts.layout[1].val = function()
    local lines, spacing = header(dashboard)
    local free = vim.api.nvim_win_get_height(alpha_win()) - #lines - below(dashboard, spacing)
    return math.max(1, math.min(8, math.floor(free / 2)))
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
