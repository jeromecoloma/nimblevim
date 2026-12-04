-- A numbered list in a frame to pick one item from: digits pick at once, j/k move, enter picks, esc
-- cancels. Nimble Vim's vim.ui.select (M.install()), so code actions and the AI modules' choices
-- show here.
--
--   ┌──────────────────────────────────────────────────┐
--   │  <icon> Code actions                       4 of 4│
--   │                                                  │
--   │▎ 1  Add PHPDoc                                   │   selected row
--   │  2  Extract method                               │
--   │                                                  │
--   │──────────────────────────────────────────────────│
--   │  enter apply    1-4 pick               esc cancel│
--   └──────────────────────────────────────────────────┘
local M = {}

local frame = require("nimblevim.ui.frame")
local input = require("nimblevim.ui.input")
local mark = require("nimblevim.ui.mark")

M.width = 52
-- Cells between the number and the item's text.
M.gap = 2

-- The list shows no cursor: a cursor group with blend 100 hides it in the terminal (:help
-- tui-cursor-shape). Returns what puts it back.
local function hide_cursor()
  vim.api.nvim_set_hl(0, "NimbleCursorHidden", { blend = 100, nocombine = true })
  local saved = vim.o.guicursor
  vim.o.guicursor = saved .. ",n:block-NimbleCursorHidden"
  return function()
    vim.o.guicursor = saved
  end
end

-- Opens the list. opts:
--   title       header text
--   icon        an icon role or name before the title (ui/icons.lua)
--   count       header text at the right (default "<n> of <n>")
--   format(item) -> string or { { text, hl }, ... } (default tostring)
--   confirm     the word after enter in the key row (default "choose")
--   width       outer width (default 52, wider for long items)
--   at          as ui/input.lua takes it (default "cursor")
--   keys        a key for each item (a letter), shown and taken instead of the numbers
--   backdrop    default: on over the editor, off over another float
-- on_choice(item, index) gets the item picked, or nil, nil on esc or when focus leaves.
-- Returns { frame, select = fn(index), close = fn } (close cancels).
function M.open(items, opts, on_choice)
  opts = opts or {}
  local n = #items
  local origin = vim.api.nvim_get_current_win()
  local zindex, backdrop = input.layer(origin)
  if opts.backdrop ~= nil then
    backdrop = opts.backdrop
  end

  local nw = #tostring(n)
  if opts.keys then
    nw = 1
    for _, key in pairs(opts.keys) do
      nw = math.max(nw, vim.api.nvim_strwidth(key))
    end
  end
  local labels, widest = {}, 0
  for i, item in ipairs(items) do
    local label = (opts.format or tostring)(item)
    if type(label) == "string" then
      label = { { (label:gsub("\n", " ")) } }
    end
    labels[i] = label
    local w = 0
    for _, chunk in ipairs(label) do
      w = w + vim.api.nvim_strwidth(chunk[1])
    end
    widest = math.max(widest, w)
  end
  local digits = opts.keys and 0 or math.min(n, 9)
  local keys = {
    { "<CR>", opts.confirm or "choose" },
    { opts.keys and "a-z" or digits > 1 and ("1-" .. digits) or "1", "pick" },
    { "<Esc>", "cancel", right = true },
  }

  local done = false
  local handle = { selected = 1, top = 1 }
  local function finish(index, restore)
    if done then
      return
    end
    done = true
    handle.show_cursor()
    handle.frame:close()
    if restore and vim.api.nvim_win_is_valid(origin) then
      vim.api.nvim_set_current_win(origin)
    end
    if index then
      on_choice(items[index], index)
    else
      on_choice(nil, nil)
    end
  end

  local f = frame.open({
    width = opts.width or math.max(M.width, nw + M.gap + widest + 2 * frame.pad + 2),
    title = opts.title or "",
    icon = opts.icon,
    count = opts.count or ("%d of %d"):format(n, n),
    body_height = n + 1,
    keys = keys,
    at = opts.at or "cursor",
    backdrop = backdrop,
    zindex = zindex,
    enter = true,
    filetype = "nimblepick",
    on_close = function()
      finish(nil, false)
    end,
    on_resize = function()
      handle.draw()
    end,
  })
  handle.frame = f
  handle.show_cursor = hide_cursor()
  vim.w[f.win].nimble_over = origin

  -- The rows that fit, the blank row over the rule kept; the selected one in view.
  function handle.draw()
    if not f:valid() then
      return
    end
    local l = f.layout
    local shown = math.max(1, l.body.height - 1)
    if handle.selected < handle.top then
      handle.top = handle.selected
    elseif handle.selected >= handle.top + shown then
      handle.top = handle.selected - shown + 1
    end
    local rows = {}
    for i = handle.top, math.min(n, handle.top + shown - 1) do
      local selected = i == handle.selected
      local row = {
        {
          ("%" .. nw .. "s"):format(opts.keys and (opts.keys[i] or "") or i),
          selected and "NimblePrompt" or "NimbleKeyLabel",
        },
        { string.rep(" ", M.gap) },
      }
      rows[#rows + 1] = vim.list_extend(row, labels[i])
    end
    rows[#rows + 1] = ""
    f:set_body(rows)
    local line = l.body.row - l.inner.row + handle.selected - handle.top
    mark.set(f.buf, line)
    pcall(vim.api.nvim_win_set_cursor, f.win, { line + 1, 0 })
  end

  function handle.select(index)
    handle.selected = math.max(1, math.min(n, index))
    handle.draw()
  end
  function handle.close()
    finish(nil, true)
  end

  local function move(by)
    return function()
      handle.select((handle.selected - 1 + by) % n + 1)
    end
  end
  for _, lhs in ipairs({ "j", "<Down>", "<C-n>", "<Tab>" }) do
    f:map(lhs, move(1))
  end
  for _, lhs in ipairs({ "k", "<Up>", "<C-p>", "<S-Tab>" }) do
    f:map(lhs, move(-1))
  end
  f:map("<CR>", function()
    finish(handle.selected, true)
  end)
  for d = 1, digits do
    f:map(tostring(d), function()
      finish(d, true)
    end)
  end
  for _, lhs in ipairs({ "<Esc>", "q", "<C-c>" }) do
    f:map(lhs, handle.close)
  end
  -- An item's own key wins over j, k and q.
  for i, key in pairs(opts.keys or {}) do
    f:map(key, function()
      finish(i, true)
    end)
  end
  handle.draw()
  return handle
end

-- vim.ui.select: the prompt is the title (without its ":"), the items numbered from 1.
function M.select(items, opts, on_choice)
  opts = opts or {}
  if #items == 0 then
    return on_choice(nil, nil)
  end
  local prompt = vim.trim((opts.prompt or ""):gsub("[:%s]+$", ""))
  M.open(items, {
    title = prompt ~= "" and prompt or "Choose",
    format = opts.format_item,
    confirm = opts.kind == "codeaction" and "apply" or nil,
    icon = opts.kind == "codeaction" and "ui.code_action" or nil,
  }, on_choice)
end

-- Becomes vim.ui.select, unless something else (a plugin, the user) has replaced Neovim's own.
function M.install()
  local info = debug.getinfo(vim.ui.select, "S")
  if info.source:find("vim/ui.lua", 1, true) then
    vim.ui.select = M.select
  end
end

-- For other dialogs with no cursor to show (the panel's restart window).
M.hide_cursor = hide_cursor

return M
