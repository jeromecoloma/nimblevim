-- A key row: "enter open    Ctrl-v split            esc close". Keys in NimbleKey, labels in
-- NimbleKeyLabel, a gap between items, an optional group pushed to the right edge. Items that do
-- not fit are dropped, the left group from its end first, then the right group.
--
-- An item is { key, label } or { text = "File tree", hl = "NimbleKeyTitle" }, with optional
-- right = true (right group), keep = true (dropped last), icon (a role or role name of
-- ui/icons.lua, shown before it) and label_icon (a role, shown between the key and the label).
-- A key written as a mapping ("<C-v>", "<CR>", "<leader>rl") is shown as the panel names it
-- ("Ctrl-v", "enter", "space rl").
local M = {}

M.gap = 4

local function width(s)
  return vim.api.nvim_strwidth(s)
end

-- The item as chunks and their width.
local function parts(item, opts)
  local out, w = {}, 0
  if item.icon then
    out[1] = require("nimblevim.ui.icons").chunk(item.icon)
    w = width(out[1][1])
  end
  if item.text then
    out[#out + 1] = { item.text, item.hl or opts.label_hl }
    return out, w + width(item.text)
  end
  local key, label = item[1] or "", item[2] or ""
  if key:find("<", 1, true) then
    key = require("nimblevim.panel.ui").label(key)
  end
  out[#out + 1] = { key, item.key_hl or opts.key_hl }
  w = w + width(key)
  if label ~= "" then
    if item.label_icon then
      local icon = item.label_icon
      vim.list_extend(out, { { " ", item.label_hl or opts.label_hl }, { icon.glyph, icon.hl } })
      w = w + 2
    end
    out[#out + 1] = { " " .. label, item.label_hl or opts.label_hl }
    w = w + 1 + width(label)
  end
  return out, w
end

local function defaults(opts)
  opts = opts or {}
  return {
    gap = opts.gap or M.gap,
    pad = opts.pad or 0,
    key_hl = opts.key_hl or "NimbleKey",
    label_hl = opts.label_hl or "NimbleKeyLabel",
    fill = opts.fill,
  }
end

-- Splits the items into the left and right groups, each entry { chunks, width, keep }.
local function groups(items, opts)
  local left, right = {}, {}
  for _, item in ipairs(items or {}) do
    local chunks, w = parts(item, opts)
    local entry = { chunks = chunks, width = w, keep = item.keep }
    table.insert(item.right and right or left, entry)
  end
  return left, right
end

local function group_width(entries, gap)
  local w = 0
  for i, e in ipairs(entries) do
    w = w + e.width + (i > 1 and gap or 0)
  end
  return w
end

local function total(left, right, opts)
  local w = 2 * opts.pad + group_width(left, opts.gap) + group_width(right, opts.gap)
  if #left > 0 and #right > 0 then
    w = w + opts.gap
  end
  return w
end

-- Drops one entry: the last one of the left group not kept, then of the right group, then any.
local function drop(left, right)
  for _, list in ipairs({ left, right }) do
    for i = #list, 1, -1 do
      if not list[i].keep then
        return table.remove(list, i)
      end
    end
  end
  return table.remove(left) or table.remove(right)
end

-- The width the items need, padding included.
---@param items table[]
---@param opts? { gap?: integer, pad?: integer }
function M.width(items, opts)
  opts = defaults(opts)
  local left, right = groups(items, opts)
  return total(left, right, opts)
end

-- The row as { text, hl } chunks exactly `width` cells wide (the natural width when nil). Spaces
-- carry opts.fill as their group (nil: none). opts: gap (4), pad (0, each side), key_hl,
-- label_hl, fill.
---@param items table[]
---@param width_? integer
---@param opts? table
---@return table[] chunks
function M.chunks(items, width_, opts)
  opts = defaults(opts)
  local left, right = groups(items, opts)
  width_ = width_ or total(left, right, opts)
  while #left + #right > 0 and total(left, right, opts) > width_ do
    drop(left, right)
  end
  local out = {}
  local function space(n)
    if n > 0 then
      out[#out + 1] = { string.rep(" ", n), opts.fill }
    end
  end
  local function add(entries)
    for i, e in ipairs(entries) do
      space(i > 1 and opts.gap or 0)
      vim.list_extend(out, e.chunks)
    end
  end
  space(math.min(opts.pad, width_))
  add(left)
  if #right > 0 then
    space(width_ - total(left, right, opts) + (#left > 0 and opts.gap or 0))
    add(right)
    space(opts.pad)
  else
    space(width_ - total(left, right, opts) + opts.pad)
  end
  return out
end

-- The same row as a string and its highlights { col_start, col_end, hl } in bytes, end exclusive.
---@return string line
---@return table[] highlights
function M.line(items, width_, opts)
  local text, hls = {}, {}
  local col = 0
  for _, chunk in ipairs(M.chunks(items, width_, opts)) do
    text[#text + 1] = chunk[1]
    if chunk[2] and chunk[2] ~= "" then
      hls[#hls + 1] = { col, col + #chunk[1], chunk[2] }
    end
    col = col + #chunk[1]
  end
  return table.concat(text), hls
end

return M
