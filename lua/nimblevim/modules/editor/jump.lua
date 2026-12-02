-- Jump on screen with leap: two characters, then the label of the match. While it asks, the
-- window's text is dimmed, the typed pair stands out in every match, and the bottom row says, after
-- the jump icon, what was typed, how many matches there are and which keys go where:
--
--   Jump back  in                          7 more matches    s f n jump there    esc stay here

-- Every match gets a label, the nearest "s", so the cursor stays where it is until one is picked.
local OPTS = { labels = "sfnut/SFNLHMUGTZ?", safe_labels = "", offset_labels = true }

local ns = vim.api.nvim_create_namespace("nimblevim.jump")
local key_ns = vim.api.nvim_create_namespace("nimblevim.jump.keys")

-- The jump asked for by s or S, and once leap starts it: { backward, typed, targets, win }.
local pending, active

local registered = false
local function colours()
  if registered then
    return
  end
  registered = true
  -- Under tokyonight these take its colours. A default link comes back after every :colorscheme.
  vim.api.nvim_set_hl(0, "NimbleJumpDim", { link = "Comment", default = true })
  vim.api.nvim_set_hl(0, "NimbleJumpDimLine", { link = "Comment", default = true })
  vim.api.nvim_set_hl(0, "NimbleJumpTyped", { link = "Title", default = true })
  vim.api.nvim_set_hl(0, "NimbleJumpLabel", { link = "Constant", default = true })
  require("nimblevim.theme").add(function(p)
    return {
      -- On the editor's own background, over any block (references to the word under the cursor).
      NimbleJumpDim = { fg = p.muted, bg = p.bg, nocombine = true },
      NimbleJumpDimLine = { fg = p.muted, bg = p.band, nocombine = true },
      NimbleJumpTyped = { fg = p.fg_bright, bold = true },
      NimbleJumpLabel = { fg = p.constant, bold = true },
    }
  end)
end

-- The matches of what was typed: leap's whole list after one character, the pair's after two.
local function targets()
  local list = active.targets
  if list and #active.typed == 2 and list.sublists then
    list = list.sublists[active.typed:sub(2, 2)]
  end
  return list or {}
end

local function bar()
  local typed = active.typed ~= "" and " " .. active.typed or nil
  local keys = {
    {
      active.backward and "Jump back" or "Jump",
      typed,
      icon = "ui.jump",
      key_hl = "NimbleKeyLabel",
      label_hl = "NimbleJumpTyped",
      keep = true,
    },
  }
  if #active.typed == 2 then
    local list, labels = targets(), {}
    for _, target in ipairs(list) do
      if target.label and (target.group or 1) == 1 and #labels < 3 then
        labels[#labels + 1] = target.label
      end
    end
    keys[#keys + 1] = { text = ("%d more %s"):format(#list, #list == 1 and "match" or "matches"), right = true }
    if #labels > 0 then
      keys[#keys + 1] = { table.concat(labels, " "), "jump there", key_hl = "NimbleJumpLabel", right = true }
    end
  end
  keys[#keys + 1] = { "<Esc>", "stay here", right = true, keep = true }
  require("nimblevim.ui.sidebar").show("jump", { keys = keys, pad = 2 })
end

-- Dims the window's text and lights the typed pair in each match, and under the cursor.
local function paint()
  local win = active.win
  if not vim.api.nvim_win_is_valid(win) then
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local info = vim.fn.getwininfo(win)[1]
  vim.hl.range(buf, ns, "NimbleJumpDim", { info.topline - 1, 0 }, { info.botline - 1, -1 }, { priority = 200 })
  local cursor = vim.api.nvim_win_get_cursor(win)
  if vim.wo[win].cursorline then
    vim.hl.range(buf, ns, "NimbleJumpDimLine", { cursor[1] - 1, 0 }, { cursor[1] - 1, -1 }, { priority = 201 })
  end
  if #active.typed < 2 then
    return
  end
  local function light(lnum, col, len)
    pcall(vim.api.nvim_buf_set_extmark, buf, ns, lnum - 1, col - 1, {
      end_col = col - 1 + len,
      hl_group = "LeapMatch",
      priority = 300,
    })
  end
  for _, target in ipairs(targets()) do
    if target.chars and target.wininfo and target.wininfo.bufnr == buf then
      light(target.pos[1], target.pos[2], #target.chars[1] + #target.chars[2])
    end
  end
  local line = vim.api.nvim_buf_get_lines(buf, cursor[1] - 1, cursor[1], false)[1] or ""
  if line:sub(cursor[2] + 1, cursor[2] + 2):lower() == active.typed:lower() then
    light(cursor[1], cursor[2] + 1, 2)
  end
end

local function leave()
  if not active then
    return
  end
  vim.on_key(nil, key_ns)
  if vim.api.nvim_win_is_valid(active.win) then
    vim.api.nvim_buf_clear_namespace(vim.api.nvim_win_get_buf(active.win), ns, 0, -1)
  end
  require("nimblevim.ui.sidebar").hide("jump")
  active = nil
end

local function enter()
  if not pending then
    return
  end
  colours()
  active = { backward = pending.backward, typed = "", win = vim.api.nvim_get_current_win() }
  pending = nil
  -- leap keeps what was typed to itself: note the first two characters on their way in.
  vim.on_key(function(key, typed)
    local ch = (typed and typed ~= "") and typed or key
    if active and #active.typed < 2 and #ch == 1 and ch:match("%g") then
      active.typed = active.typed .. ch
    end
  end, key_ns)
end

local function redraw()
  if active then
    paint()
    bar()
  end
end

local function setup()
  -- And its matches: keep the last list it found.
  local search = require("leap.search")
  local get_targets = search.get_targets
  search.get_targets = function(...)
    local list = get_targets(...)
    if active then
      active.targets = list
    end
    return list
  end
  local group = vim.api.nvim_create_augroup("nimblevim.jump", { clear = true })
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "LeapEnter", callback = enter })
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "LeapRedraw", callback = redraw })
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "LeapLeave", callback = leave })
end

local function jump(args)
  return function()
    pending = { backward = args.backward or false }
    local ok, err = pcall(require("leap").leap, vim.tbl_extend("force", args, { opts = OPTS }))
    pending = nil
    leave()
    if not ok then
      error(err, 0)
    end
  end
end

return {
  id = "editor.jump",
  name = "Jump on screen",
  group = "Editor",
  default = true,
  keys = {
    { "n", "s", jump({ inclusive = true }), desc = "Jump anywhere on screen, forward" },
    { "n", "S", jump({ backward = true }), desc = "Jump anywhere on screen, back" },
  },
  plugins = function()
    return {
      { url = "https://codeberg.org/andyg/leap.nvim", name = "leap.nvim", lazy = true, config = setup },
    }
  end,
}
