-- The plugin manager (lazy.nvim) and tool installer (Mason) windows in the frame's look: a rounded
-- border on the dim backdrop, the drawn sizes, words instead of icons, and the selected row with
-- its bar (ui/mark.lua).
local M = {}

local frame = require("nimblevim.ui.frame")

-- Sizes inside the border on a 150x42 screen, as fractions both plugins scale by. The half cell
-- makes their floor() land on the drawn size.
local function fraction(n, whole)
  return (n + 0.5) / whole
end

-- lazy.nvim's `ui`. A reason shows as "event VimEnter": the word, then the value. The leading
-- space of each word puts two spaces between a plugin's time and its reasons, and between reasons.
M.lazy = {
  size = { width = fraction(138, 150), height = fraction(32, 42) },
  border = "rounded",
  backdrop = frame.blend,
  pills = true,
  icons = {
    cmd = " cmd",
    config = "",
    debug = "",
    event = " event",
    favorite = "",
    ft = " ft",
    init = " init",
    import = " import",
    keys = " keys",
    lazy = "",
    loaded = "",
    not_loaded = "",
    plugin = " plugin",
    runtime = " runtime",
    require = " require",
    source = " source",
    start = " start",
    task = "",
    list = { "-", "-", "-", "-" },
  },
}

-- Mason's `ui` (modules/editor/lsp.lua).
M.mason = {
  border = "rounded",
  backdrop = frame.blend,
  width = fraction(84, 150),
  height = fraction(31, 42),
  icons = {
    package_installed = "",
    package_pending = "",
    package_uninstalled = "",
  },
}

-- Groups each window takes in place of the global ones: lazy.nvim draws plugin load times in
-- Bold; Mason its "Language Filter:" in Bold and its notes in Comment (italic under Nimble).
local MAP = {
  lazy = { "Bold:LazyComment" },
  mason = { "Bold:MasonHeading", "Comment:MasonMuted", "WinBar:MasonNormal", "WinBarNC:MasonNormal" },
}

-- The border on the backdrop's colour and the selected row, once the plugin has set up its window.
function M.window(win)
  if not (win and vim.api.nvim_win_is_valid(win)) or vim.api.nvim_win_get_config(win).relative == "" then
    return
  end
  local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
  local hl = vim.wo[win].winhighlight
  for _, item in ipairs(vim.list_extend({ "FloatBorder:NimbleFrameBorderDim" }, MAP[ft] or {})) do
    if not hl:find(item:match("^[^:]+:"), 1, true) then
      hl = (hl == "" and "" or hl .. ",") .. item
    end
  end
  vim.wo[win].winhighlight = hl
  if ft == "mason" then
    -- The blank row above the header.
    vim.wo[win].winbar = " "
  elseif ft == "lazy" then
    vim.wo[win].concealcursor = "n"
  end
  require("nimblevim.ui.mark").window(win)
end

-- lazy.nvim puts a plugin's name 5 cells in (its padding, two spaces, the icon, a space); the
-- drawing has it 4 in: one space is hidden on each plugin row.
local hide = vim.api.nvim_create_namespace("nimblevim.managers.lazy")
vim.api.nvim_set_decoration_provider(hide, {
  on_win = function(_, _, buf)
    return vim.bo[buf].filetype == "lazy"
  end,
  on_line = function(_, _, buf, row)
    local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
    if line and line:find("^     %S") then
      pcall(vim.api.nvim_buf_set_extmark, buf, hide, row, 0, { end_col = 1, conceal = "", ephemeral = true })
    end
  end,
})

-- A blank row between Mason's link and its tabs, as drawn. Mason rewrites its whole buffer on every
-- change, so the row is placed again after each one.
local gap = vim.api.nvim_create_namespace("nimblevim.managers.mason")
local function mason_gap(buf)
  local placing = false
  local function place()
    placing = false
    if not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    vim.api.nvim_buf_clear_namespace(buf, gap, 0, -1)
    for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, 8, false)) do
      if line:find("https://github.com/mason-org/mason.nvim", 1, true) then
        vim.api.nvim_buf_set_extmark(buf, gap, i - 1, 0, { virt_lines = { { { "" } } } })
        return
      end
    end
  end
  vim.api.nvim_buf_attach(buf, false, {
    on_lines = function()
      if not placing then
        placing = true
        vim.schedule(place)
      end
    end,
  })
  place()
end

function M.setup()
  -- lazy.nvim reads its ui options each time a window opens; its first install window, opened
  -- before Nimble Vim loads, keeps lazy.nvim's own.
  local ok, config = pcall(require, "lazy.core.config")
  if ok and config.options and config.options.ui then
    config.options.ui = vim.tbl_deep_extend("force", config.options.ui, M.lazy)
  end
  local group = vim.api.nvim_create_augroup("nimblevim.managers", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = { "lazy", "mason" },
    callback = function(ev)
      vim.schedule(function()
        M.window(vim.fn.bufwinid(ev.buf))
        if ev.match == "mason" and vim.api.nvim_buf_is_valid(ev.buf) then
          mason_gap(ev.buf)
        end
      end)
    end,
  })
  -- lazy.nvim sets its window highlights again after a resize.
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "LazyFloatResized",
    callback = function()
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "lazy" then
          M.window(win)
        end
      end
    end,
  })
end

return M
