-- The multi-cursor panel and cursor cells, drawn beside multicursors.nvim without changing it. The
-- plugin's own hydra hint is off (hint_config = false); while one of its hydras runs, a frame at the
-- right lists the main keys of that mode under a count of the selections. The last character of each
-- selection is drawn as a cursor: solid on the main one, muted on the others.
--
-- The plugin has no events, so both follow what it leaves on screen: its selection extmarks
-- (namespaces "multicursors" and "multicursorsmaincursor") and the name of the active hydra.
local M = {}

local frame = require("nimblevim.ui.frame")

M.width = 39
-- Distance from the screen's right edge; the panel is centred top to bottom.
M.right = 3
M.key_width = 6

local function rows(...)
  return { ... }
end

-- The keys each mode lists, in sections. Keys are shown as written.
M.modes = {
  ["MC Normal"] = {
    title = "Multi-cursor",
    noun = "selection",
    sections = {
      {
        "Add selections",
        rows(
          { "n", "find next" },
          { "N", "find prev" },
          { "q", "skip find next" },
          { "Q", "skip find prev" },
          { "Ctrl-a", "find all" },
          { "j", "create down" },
          { "k", "create up" }
        ),
      },
      {
        "Change them",
        rows(
          { "i", "insert mode" },
          { "a", "append mode" },
          { "c", "change mode" },
          { "e", "extend mode" },
          { "r", "replace selections text" },
          { "d", "delete" },
          { "y", "yank" },
          { "p", "paste after" }
        ),
      },
      { "Leave", rows({ ",", "clear others" }, { "esc", "exit" }) },
    },
  },
  ["MC Insert"] = {
    title = "Multi-cursor insert",
    noun = "cursor",
    sections = {
      {
        "Type at every cursor",
        rows(
          { "enter", "new line" },
          { "BS", "backspace" },
          { "Del", "delete char" },
          { "Ctrl-w", "delete word backward" },
          { "Ctrl-u", "delete to line start" }
        ),
      },
      {
        "Move them",
        rows(
          { "arrows", "move" },
          { "Home", "start of line" },
          { "End", "end of line" },
          { "Ctrl-Left", "word backward" },
          { "Ctrl-Right", "word forward" }
        ),
      },
      { "Leave", rows({ "esc", "back to selections" }) },
    },
  },
  ["MC Extend"] = {
    title = "Multi-cursor extend",
    noun = "selection",
    sections = {
      {
        "Extend them",
        rows(
          { "h", "char left" },
          { "l", "char right" },
          { "j", "char down" },
          { "k", "char up" },
          { "w", "start word forward" },
          { "e", "end word forward" },
          { "b", "start word backward" },
          { "^", "start of line" },
          { "$", "end of line" }
        ),
      },
      {
        "Syntax tree",
        rows({ "t", "node parent" }, { "r", "first child" }, { "y", "last child" }),
      },
      {
        "Other",
        rows({ "o", "toggle anchor" }, { "u", "undo last extend" }, { "c", "custom motion" }),
      },
      { "Leave", rows({ "esc", "back to selections" }) },
    },
  },
}

-- The panel's body lines for a mode: each section's heading after its icon (KIT.md "Heading
-- icons"; a heading with none keeps the place), and its rows under the heading's text.
function M.body(mode)
  local icons = require("nimblevim.ui.icons")
  local spec = M.modes[mode]
  local width = M.key_width
  for _, section in ipairs(spec.sections) do
    for _, row in ipairs(section[2]) do
      width = math.max(width, vim.api.nvim_strwidth(row[1]))
    end
  end
  local lines = {}
  for i, section in ipairs(spec.sections) do
    if i > 1 then
      lines[#lines + 1] = ""
    end
    local icon = icons.heading(section[1])
    lines[#lines + 1] = { icon and icons.chunk(icon) or { "  " }, { section[1], "NimbleFrameTitle" } }
    for _, row in ipairs(section[2]) do
      local pad = string.rep(" ", width - vim.api.nvim_strwidth(row[1]) + 2)
      lines[#lines + 1] = { { "  " }, { row[1], "NimbleKey" }, { pad }, { row[2], "NimbleKeyLabel" } }
    end
  end
  return lines
end

function M.count_text(mode, n)
  local noun = M.modes[mode].noun
  return ("%d %s%s"):format(n, noun, n == 1 and "" or "s")
end

local multi_ns, main_ns
local function namespaces()
  if not multi_ns then
    local all = vim.api.nvim_get_namespaces()
    multi_ns, main_ns = all.multicursors, all.multicursorsmaincursor
  end
  return multi_ns, main_ns
end

-- The selections of a buffer: { main = bool, row, col, end_row, end_col } each.
function M.selections(buf)
  local multi, main = namespaces()
  local out = {}
  for _, item in ipairs({ { main, true }, { multi, false } }) do
    if item[1] then
      for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, item[1], 0, -1, { details = true })) do
        out[#out + 1] = {
          main = item[2],
          row = m[2],
          col = m[3],
          end_row = m[4].end_row or m[2],
          end_col = m[4].end_col or m[3],
        }
      end
    end
  end
  return out
end

-- The active multicursors hydra ("MC Normal", "MC Insert", "MC Extend"), or nil.
function M.mode()
  if not package.loaded["hydra"] then
    return
  end
  local name = require("hydra.statusline").get_name()
  return M.modes[name] and name or nil
end

local panel -- the open frame
local shown = {} -- what it shows: mode, count
local restore_cursor -- puts the terminal cursor back while it is hidden

-- Outside insert mode the cursor cells stand for the cursors, so the terminal's own cursor (at the
-- start of the main selection) is hidden: a cursor group with blend 100 (:help tui-cursor-shape).
local function hide_cursor(hide)
  if hide and not restore_cursor then
    vim.api.nvim_set_hl(0, "NimbleCursorHidden", { blend = 100, nocombine = true })
    local saved = vim.o.guicursor
    vim.o.guicursor = saved .. ",n:block-NimbleCursorHidden"
    restore_cursor = function()
      vim.o.guicursor = saved
    end
  elseif not hide and restore_cursor then
    restore_cursor()
    restore_cursor = nil
  end
end

local function close()
  hide_cursor(false)
  if panel and panel:valid() then
    panel:close()
  end
  panel = nil
  shown = {}
end

local function open(mode, n)
  close()
  local body = M.body(mode)
  -- Wider than M.width when a row needs it.
  local widest = 0
  for _, line in ipairs(body) do
    local w = 0
    for _, chunk in ipairs(type(line) == "table" and line or {}) do
      w = w + vim.api.nvim_strwidth(chunk[1])
    end
    widest = math.max(widest, w)
  end
  panel = frame.open({
    width = math.max(M.width, widest + 2 * frame.pad + 2),
    body_height = #body,
    icon = "ui.multi_cursor",
    title = M.modes[mode].title,
    count = M.count_text(mode, n),
    body = body,
    at = { right = M.right },
    backdrop = false,
    focusable = false,
    filetype = "nimblemulticursor",
    on_close = function(f)
      if panel == f then
        panel = nil
        shown = {}
        hide_cursor(false)
      end
    end,
  })
  shown = { mode = mode, count = n }
end

local function wanted()
  local n = #M.selections(vim.api.nvim_get_current_buf())
  return M.mode() or (n > 0 and shown.mode) or nil, n
end

-- Whether M.update() would change anything.
local function stale()
  local mode, n = wanted()
  if not mode or n == 0 then
    return panel ~= nil
  end
  return mode ~= shown.mode
    or n ~= shown.count
    or not (panel and panel:valid())
    or (restore_cursor ~= nil) ~= (mode ~= "MC Insert")
end

-- Brings the panel in line with the plugin: open for the active hydra, closed when it is gone.
-- Between two hydras (the plugin waits a moment before going back to normal) the panel keeps the
-- mode it shows while selections remain.
function M.update()
  local mode, n = wanted()
  if not mode or n == 0 then
    return close()
  end
  if mode ~= shown.mode or not (panel and panel:valid()) then
    open(mode, n)
  elseif n ~= shown.count then
    shown.count = n
    panel:set_count(M.count_text(mode, n))
  end
  hide_cursor(mode ~= "MC Insert")
end

-- The open panel's frame, for tests.
function M.panel()
  return panel and panel:valid() and panel or nil
end

local provider = vim.api.nvim_create_namespace("nimblevim.multicursor")
local pending = false

local function later()
  if pending then
    return
  end
  pending = true
  vim.schedule(function()
    pending = false
    M.update()
  end)
end

-- The byte range of the last character of a selection, or nil when it is empty or spans lines.
local function last_char(buf, s)
  if s.end_row ~= s.row or s.end_col <= s.col then
    return
  end
  local line = vim.api.nvim_buf_get_lines(buf, s.row, s.row + 1, false)[1] or ""
  return s.end_col - 1 + vim.str_utf_start(line, s.end_col), s.end_col
end

-- The cursor cells of a buffer's selections on rows top to bottom (0-based, all when left out):
-- { row, col, end_col, hl } each.
function M.cells(buf, top, bottom)
  local out = {}
  for _, s in ipairs(M.selections(buf)) do
    if s.row >= (top or 0) and s.row <= (bottom or math.huge) then
      local col, end_col = last_char(buf, s)
      if col then
        out[#out + 1] = {
          row = s.row,
          col = col,
          end_col = end_col,
          hl = s.main and "MultiCursorMainCursor" or "MultiCursorCursor",
        }
      end
    end
  end
  return out
end

function M.setup()
  vim.api.nvim_set_decoration_provider(provider, {
    on_start = function()
      if not package.loaded["hydra"] then
        return false
      end
      -- Scheduled only when what the panel shows is out of date: a callback on every redraw keeps
      -- Neovim from ever being idle when something redraws on SafeState (nvim-scrollbar's search
      -- marks), and so from firing CursorHoldI, which multicursors.nvim types at the other cursors on.
      if (panel or M.mode()) and stale() then
        later()
      end
      return true
    end,
    on_win = function(_, _, buf, top, bottom)
      local multi, main = namespaces()
      if not multi and not main then
        return false
      end
      for _, c in ipairs(M.cells(buf, top, bottom)) do
        pcall(vim.api.nvim_buf_set_extmark, buf, provider, c.row, c.col, {
          end_col = c.end_col,
          hl_group = c.hl,
          priority = 5000,
          ephemeral = true,
        })
      end
      return false
    end,
  })
end

return M
