-- The search count ("2 of 4") at the end of the line, while the cursor is on a match and the
-- matches are highlighted, and on the match shown while a search is typed. Neovim's own count is
-- off ('shortmess' S). It is worked out as the window is drawn, so it goes with the highlight: Esc
-- (:nohlsearch) and H take it away.
local M = {}

M.ns = vim.api.nvim_create_namespace("nimblevim.search_count")
M.maxcount = 999

local function count(pattern, cursor)
  local ok, r = pcall(vim.fn.searchcount, {
    pattern = pattern,
    pos = { cursor[1], cursor[2] + 1, 0 },
    maxcount = M.maxcount,
    timeout = 100,
  })
  if not ok or not r.total or r.total == 0 or r.incomplete == 1 then
    return
  end
  local total = r.incomplete == 2 and (">" .. M.maxcount) or tostring(r.total)
  return ("%d of %s"):format(r.current, total)
end

-- Whether a match of pattern starts at the cursor.
local function on_match(pattern, cursor)
  local ok, pos = pcall(vim.fn.searchpos, pattern, "cnW", cursor[1])
  return ok and pos[1] == cursor[1] and pos[2] == cursor[2] + 1
end

-- The pattern to count: the one being typed after / or ? (incsearch puts the cursor on its match
-- while the window is drawn), else the last search while it is highlighted.
local function pattern()
  local kind = vim.fn.getcmdtype()
  if vim.api.nvim_get_mode().mode == "c" and (kind == "/" or kind == "?") then
    return vim.o.incsearch and vim.fn.getcmdline() or ""
  end
  if vim.o.hlsearch and vim.v.hlsearch == 1 then
    return vim.fn.getreg("/")
  end
  return ""
end

local last = {}

-- The count the current window shows, or nil.
function M.text()
  local pat = pattern()
  if pat == "" then
    return
  end
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  local cursor = vim.api.nvim_win_get_cursor(win)
  local key = table.concat({ pat, win, buf, cursor[1], cursor[2], vim.b[buf].changedtick }, "\0")
  if last.key ~= key then
    last = { key = key, text = on_match(pat, cursor) and count(pat, cursor) or nil }
  end
  return last.text
end

function M.setup()
  vim.api.nvim_set_decoration_provider(M.ns, {
    on_win = function(_, win, buf, top, bottom)
      if win ~= vim.api.nvim_get_current_win() then
        return false
      end
      local text = M.text()
      local row = vim.api.nvim_win_get_cursor(win)[1] - 1
      if text and row >= top and row <= bottom then
        pcall(vim.api.nvim_buf_set_extmark, buf, M.ns, row, 0, {
          virt_text = { { "  " .. text, "NimbleSearchCount" } },
          virt_text_pos = "eol",
          hl_mode = "combine",
          ephemeral = true,
        })
      end
      return false
    end,
  })
end

return M
