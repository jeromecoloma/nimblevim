-- The problem on the cursor's line, after the code: two blank cells, its icon in the status colour,
-- a space, then its text at 0.7 opacity (DiagnosticVirtualText*), cut short of the scrollbar
-- column (ui/line_end.lua). The worst problem of the line shows, one per source.
-- vim.diagnostic's own virtual_text with current_line draws the same place but gives the icon the
-- text's colour, so this is a diagnostic handler of its own: switched on by
-- vim.diagnostic.config({ nimble_line = true }).
local M = {}

local icons = require("nimblevim.ui.icons")
local line_end = require("nimblevim.ui.line_end")

local GROUPS = { "Error", "Warn", "Info", "Hint" }

M.shown = {} -- [buf][diagnostic namespace] = { ns, diagnostics }
local group = vim.api.nvim_create_augroup("nimblevim.diagnostic_line", { clear = true })

-- The virtual text of one line's problems: { chunks } for the worst one, or nil.
function M.chunks(diagnostics)
  local worst
  for _, d in ipairs(diagnostics) do
    if not worst or d.severity < worst.severity then
      worst = d
    end
  end
  if not worst then
    return nil
  end
  local icon = icons.diagnostic(worst.severity)
  local message = worst.message:gsub("\r", ""):gsub("\n", "  ")
  return {
    { " " },
    { icon.glyph, icon.hl },
    { " " .. message, "DiagnosticVirtualText" .. (GROUPS[worst.severity] or "Error") },
  }
end

-- The cursor's line in buf: in the current window, else in a window that shows buf.
local function cursor_line(buf)
  local win = vim.api.nvim_get_current_buf() == buf and 0 or vim.fn.bufwinid(buf)
  if win == -1 then
    return nil
  end
  return vim.api.nvim_win_get_cursor(win)[1] - 1
end

local function draw(buf)
  local lnum = cursor_line(buf)
  for _, s in pairs(M.shown[buf] or {}) do
    vim.api.nvim_buf_clear_namespace(buf, s.ns, 0, -1)
    local here = vim.tbl_filter(function(d)
      return d.lnum == lnum
    end, s.diagnostics)
    local chunks = lnum and M.chunks(here)
    local win = chunks and line_end.win(buf)
    if win then
      chunks = line_end.fit(chunks, line_end.room(win, buf, lnum, s.ns))
    end
    if chunks then
      vim.api.nvim_buf_set_extmark(buf, s.ns, lnum, 0, { virt_text = chunks, hl_mode = "combine" })
    end
  end
end

-- Draws the problem again, fitted to the room the other end-of-line text leaves now.
function M.redraw(buf)
  if M.shown[buf] and vim.api.nvim_buf_is_valid(buf) then
    draw(buf)
  end
end

-- The namespaces it draws in for buf, as a set.
function M.namespaces(buf)
  local out = {}
  for _, s in pairs(M.shown[buf] or {}) do
    out[s.ns] = true
  end
  return out
end

M.handler = {
  show = function(namespace, buf, diagnostics)
    buf = buf == 0 and vim.api.nvim_get_current_buf() or buf
    if not vim.api.nvim_buf_is_loaded(buf) then
      return
    end
    local ns = vim.diagnostic.get_namespace(namespace)
    ns.user_data.nimble_line_ns = ns.user_data.nimble_line_ns
      or vim.api.nvim_create_namespace(("nimblevim.%s.diagnostic_line"):format(ns.name))
    if not M.shown[buf] then
      M.shown[buf] = {}
      vim.api.nvim_create_autocmd("CursorMoved", {
        group = group,
        buffer = buf,
        callback = function()
          draw(buf)
        end,
      })
      vim.api.nvim_create_autocmd("BufWipeout", {
        group = group,
        buffer = buf,
        callback = function()
          M.shown[buf] = nil
        end,
      })
    end
    M.shown[buf][namespace] = { ns = ns.user_data.nimble_line_ns, diagnostics = diagnostics }
    draw(buf)
  end,
  hide = function(namespace, buf)
    local s = M.shown[buf] and M.shown[buf][namespace]
    if s then
      M.shown[buf][namespace] = nil
      if vim.api.nvim_buf_is_valid(buf) then
        vim.api.nvim_buf_clear_namespace(buf, s.ns, 0, -1)
      end
    end
  end,
}

function M.setup()
  vim.diagnostic.handlers.nimble_line = M.handler
end

return M
