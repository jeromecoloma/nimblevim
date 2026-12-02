-- The plugin manager (lazy.nvim) and tool installer (Mason) windows in the frame's look: the frame's
-- border on the window's fill, the fading backdrop, the drawn sizes, words instead of icons, and the
-- selected row with its bar (ui/mark.lua).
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
  border = frame.border,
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
  border = frame.border,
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

-- lazy.nvim's buffer starts with a blank line; the drawing has the buttons right under the border.
-- The view starts on line 2 (with no 'scrolloff' to pull it back), and the cursor, which lazy.nvim
-- leaves on line 1, goes to the first plugin when the window opens, else to line 2.
local function lazy_top(win)
  if not vim.api.nvim_win_is_valid(win) then
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  if vim.api.nvim_win_get_cursor(win)[1] == 1 then
    local row = vim.b[buf].nimble_lazy_shown and 2 or nil
    if not row then
      for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
        if line:find("^     %S") then
          row = i
          vim.b[buf].nimble_lazy_shown = true
          break
        end
      end
    end
    if not row or row > vim.api.nvim_buf_line_count(buf) then
      return
    end
    vim.api.nvim_win_set_cursor(win, { row, 0 })
  end
  if vim.fn.line("w0", win) == 1 then
    vim.api.nvim_win_call(win, function()
      vim.fn.winrestview({ topline = 2 })
    end)
  end
end

local function follow_lazy(win)
  local buf = vim.api.nvim_win_get_buf(win)
  if vim.b[buf].nimble_lazy_top then
    return
  end
  vim.b[buf].nimble_lazy_top = true
  vim.wo[win].scrolloff = 0
  local function later()
    vim.schedule(function()
      lazy_top(win)
    end)
  end
  vim.api.nvim_buf_attach(buf, false, {
    on_lines = function()
      if not vim.api.nvim_win_is_valid(win) then
        return true
      end
      later()
    end,
  })
  vim.api.nvim_create_autocmd("CursorMoved", { buffer = buf, callback = later })
  later()
end

-- The border on the window's fill and the selected row, once the plugin has set up its window.
function M.window(win)
  if not (win and vim.api.nvim_win_is_valid(win)) or vim.api.nvim_win_get_config(win).relative == "" then
    return
  end
  local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
  local hl = vim.wo[win].winhighlight
  for _, item in ipairs(vim.list_extend({ "FloatBorder:NimbleFrameBorder" }, MAP[ft] or {})) do
    if not hl:find(item:match("^[^:]+:"), 1, true) then
      hl = (hl == "" and "" or hl .. ",") .. item
    end
  end
  vim.wo[win].winhighlight = hl
  if vim.wo[win].conceallevel == 0 then
    vim.wo[win].conceallevel = 2
  end
  vim.wo[win].concealcursor = "n"
  if ft == "lazy" then
    follow_lazy(win)
  end
  -- Mason's selected name is bright and bold; lazy.nvim's row keeps its colours and weights, its
  -- name is lit by the provider below.
  require("nimblevim.ui.mark").window(win, { line = ft == "mason" and "NimbleSelect" or "Visual" })
end

-- lazy.nvim colours as drawn: the words of a load reason muted ("event" in "event VimEnter"), the
-- key alone lit in a button ("(I)"), the names of plugins not loaded muted, and the selected name
-- bright and bold. Returns { { from, to, group } } for row (0-based) of the window's buffer.
function M.lazy_colours(win, row)
  local buf = vim.api.nvim_win_get_buf(win)
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
  local out = {}
  local function paint(from, to, hl)
    out[#out + 1] = { from, to, hl }
  end
  local ok, config = pcall(require, "lazy.core.config")
  if not ok then
    return out
  end
  local marks = vim.api.nvim_buf_get_extmarks(buf, config.ns, { row, 0 }, { row, -1 }, { details = true })
  local buttons = {}
  for _, m in ipairs(marks) do
    if m[4].hl_group == "LazyButton" then
      buttons[#buttons + 1] = { m[3], m[4].end_col }
    end
  end
  for _, m in ipairs(marks) do
    local hl, from, to = m[4].hl_group, m[3], m[4].end_col
    local text = to and line:sub(from + 1, to) or ""
    if type(hl) == "string" and hl:find("^LazyReason") and text:find("^ ?%l+ $") then
      paint(from, to, "LazyComment")
    elseif hl == "LazySpecial" and text:find("^%(.%)$") then
      for _, b in ipairs(buttons) do
        if from >= b[1] and to <= b[2] then
          paint(from, from + 1, "NimbleLazyButton")
          paint(to - 1, to, "NimbleLazyButton")
        end
      end
    end
  end
  if not line:find("^     %S") then
    return out
  end
  local to = (line:find(" ", 6, true) or #line + 1) - 1
  if vim.api.nvim_win_get_cursor(win)[1] == row + 1 then
    paint(5, to, "NimbleSelect")
    return out
  end
  local view = package.loaded["lazy.view"]
  local plugin = view and view.view and view.view.render and view.view.render:get_plugin(row + 1)
  if plugin and not plugin._.loaded then
    paint(5, to, "LazyComment")
  end
  return out
end

-- lazy.nvim and Mason put a name 5 cells in (padding, two spaces, the icon, a space); the drawings
-- have it 4 in: one space is hidden on each plugin or package row.
local hide = vim.api.nvim_create_namespace("nimblevim.managers.lazy")
vim.api.nvim_set_decoration_provider(hide, {
  on_win = function(_, _, buf)
    local ft = vim.bo[buf].filetype
    return ft == "lazy" or ft == "mason"
  end,
  on_line = function(_, win, buf, row)
    local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
    if not line then
      return
    end
    if line:find("^     %S") then
      pcall(vim.api.nvim_buf_set_extmark, buf, hide, row, 0, { end_col = 1, conceal = "", ephemeral = true })
    end
    if vim.bo[buf].filetype == "lazy" then
      local ok, colours = pcall(M.lazy_colours, win, row)
      for _, c in ipairs(ok and colours or {}) do
        pcall(vim.api.nvim_buf_set_extmark, buf, hide, row, c[1], { end_col = c[2], hl_group = c[3], priority = 4200, ephemeral = true })
      end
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
