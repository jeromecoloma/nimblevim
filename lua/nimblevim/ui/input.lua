-- A one-line input in a frame: a title, a field, an optional hint line and a key row. Nimble Vim's
-- vim.ui.input (M.install()), so LSP rename, the panel's settings and Emmet ask through it.
--
--   ┌────────────────────────────────────────────┐
--   │  <icon> Rename                             │
--   │                                            │
--   │  ▒▒subtotal▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒  │   field
--   │                                            │
--   │──────────────────────────────────────────  │
--   │  enter rename                    esc cancel│
--   └────────────────────────────────────────────┘
local M = {}

local frame = require("nimblevim.ui.frame")

M.width = 46
-- Blank cells between the field's edge and its text, each side.
M.field_pad = 2

-- Prompts callers send, as the title, the word on enter and the title's icon.
local KNOWN = {
  ["New Name"] = { "Rename", "rename", "ui.rename" },
}

local function finish_insert()
  if vim.fn.mode() == "i" then
    vim.cmd.stopinsert()
  end
end

-- Where a dialog goes in the window stack: over the editor at zindex 50 on a backdrop, or over
-- another float (the panel) just above it without one. Its windows get w:nimble_over = the window
-- it was opened from, so that window does not close when focus moves into the dialog.
function M.layer(origin)
  local config = vim.api.nvim_win_get_config(origin)
  if config.relative ~= "" then
    return math.max(50, (config.zindex or 50) + 2), false
  end
  return 50, true
end

-- Opens the input. opts:
--   title       header text
--   icon        an icon role or name before the title (ui/icons.lua)
--   default     the text the field starts with; the cursor goes after it, in Insert mode
--   hint        a muted line under the field ("End with / to add a folder")
--   at          "cursor" (default): under the cursor's line; { row = r, col = c }: under screen row
--               r with the title at screen column c (0-based); or anything frame.layout() takes
--   width       outer width (default 46)
--   keys        key row items (ui/keyrow.lua); default enter <confirm> and esc cancel; false: none
--   confirm     the word after enter in the default key row (default "confirm")
--   keys_at     "frame" (default): the rule and key row inside the frame; "bottom": on the last
--               screen row (ui/sidebar.lua), the title first
--   backdrop    default: on over the editor, off over another float
-- on_confirm(text) gets the field's text on enter, nil on esc or when focus leaves.
-- Returns { frame, win, buf, close = fn } (close cancels).
function M.open(opts, on_confirm)
  opts = opts or {}
  local origin = vim.api.nvim_get_current_win()
  local cursor = vim.api.nvim_win_get_cursor(origin)
  local zindex, backdrop = M.layer(origin)
  if opts.backdrop ~= nil then
    backdrop = opts.backdrop
  end
  local keys = opts.keys
  if keys == nil then
    keys = { { "<CR>", opts.confirm or "confirm" }, { "<Esc>", "cancel", right = true } }
  end
  local bottom = keys and opts.keys_at == "bottom"

  local done = false
  local handle = {}
  local function finish(text, restore)
    if done then
      return
    end
    done = true
    if bottom then
      require("nimblevim.ui.sidebar").hide("input")
    end
    handle.frame:close()
    if restore and vim.api.nvim_win_is_valid(origin) then
      vim.api.nvim_set_current_win(origin)
      -- Leaving Insert mode moves the cursor back a cell; the caller reads the position.
      pcall(vim.api.nvim_win_set_cursor, origin, cursor)
    end
    on_confirm(text)
  end

  local f = frame.open({
    width = opts.width or M.width,
    title = opts.title or "",
    icon = opts.icon,
    field = true,
    -- The hint has a blank row under it, as drawn.
    body = opts.hint and { { { opts.hint, "NimbleKeyLabel" } }, "" } or nil,
    body_height = opts.hint and 2 or 0,
    keys = not bottom and keys or nil,
    at = opts.at or "cursor",
    backdrop = backdrop,
    zindex = zindex,
    filetype = "nimbleinputframe",
    on_close = function()
      finish(nil, false)
    end,
    on_resize = function(f)
      if handle.win and vim.api.nvim_win_is_valid(handle.win) then
        vim.api.nvim_win_set_config(handle.win, M.field(f.layout))
      end
    end,
  })
  handle.frame = f

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "nimbleinput"
  vim.b[buf].miniindentscope_disable = true
  vim.b[buf].completion = false
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { ((opts.default or ""):gsub("\n", " ")) })
  local win = vim.api.nvim_open_win(
    buf,
    false,
    vim.tbl_extend("force", M.field(f.layout), { style = "minimal", zindex = zindex + 1, noautocmd = true })
  )
  vim.wo[win].winhighlight = "Normal:NimbleField,NormalFloat:NimbleField"
  vim.wo[win].wrap = false
  vim.wo[win].sidescrolloff = 0
  vim.w[win].nimble_over = origin
  vim.w[f.win].nimble_over = origin
  handle.win, handle.buf = win, buf
  f:attach(win)

  local function confirm()
    local text = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or ""
    finish_insert()
    vim.schedule(function()
      finish(text, true)
    end)
  end
  local function cancel()
    finish_insert()
    vim.schedule(function()
      finish(nil, true)
    end)
  end
  local map = function(modes, lhs, fn)
    vim.keymap.set(modes, lhs, fn, { buffer = buf, nowait = true, silent = true })
  end
  map({ "i", "n" }, "<CR>", confirm)
  map({ "i", "n" }, "<Esc>", cancel)
  map({ "i", "n" }, "<C-c>", cancel)
  map("n", "q", cancel)
  handle.close = cancel

  if bottom then
    require("nimblevim.ui.sidebar").show("input", { title = opts.title, keys = keys })
  end
  vim.api.nvim_set_current_win(win)
  -- nvim-cmp has no buffer variable to stay away; its per-buffer setup needs the buffer current.
  if package.loaded.cmp then
    pcall(require("cmp").setup.buffer, { enabled = false })
  end
  vim.api.nvim_win_set_cursor(win, { 1, #vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] })
  vim.cmd("startinsert!")
  return handle
end

-- The field window's config: on the frame's field row, M.field_pad cells in from each end.
function M.field(layout)
  local fl = layout.field
  return {
    relative = "editor",
    row = fl.row,
    col = fl.col + M.field_pad,
    width = math.max(1, fl.width - 2 * M.field_pad),
    height = 1,
  }
end

-- vim.ui.input: the prompt is the title (without its ": "); the frame widens for a long default.
function M.input(opts, on_confirm)
  opts = opts or {}
  local prompt = vim.trim((opts.prompt or ""):gsub("[:%s]+$", ""))
  local known = KNOWN[prompt]
  local default = opts.default or ""
  local need = vim.api.nvim_strwidth(default) + 1 + 2 * (M.field_pad + frame.pad) + 2
  M.open({
    title = known and known[1] or (prompt ~= "" and prompt or "Input"),
    confirm = known and known[2],
    icon = known and known[3],
    default = default,
    width = math.max(M.width, need),
  }, on_confirm)
end

-- Becomes vim.ui.input, unless something else (a plugin, the user) has replaced Neovim's own.
function M.install()
  local info = debug.getinfo(vim.ui.input, "S")
  if info.source:find("vim/ui.lua", 1, true) then
    vim.ui.input = M.input
  end
end

return M
