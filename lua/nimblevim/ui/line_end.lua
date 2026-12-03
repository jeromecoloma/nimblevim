-- Text after the end of a line (the cursor line's problem, the blame beside the change preview)
-- stops short of the window's last column, where the scrollbar is: what does not fit is cut, with
-- "…" at the end.
local M = {}

local function width(chunks)
  local w = 0
  for _, c in ipairs(chunks) do
    w = w + vim.api.nvim_strwidth(c[1])
  end
  return w
end

-- The cells free after the end of row (0-based) of buf as win shows it, before the window's last
-- column, and after the end-of-line text already there (each after a space, as Neovim draws
-- them). skip: a namespace, or a set of them, whose text is left out of the count.
function M.room(win, buf, row, skip)
  skip = type(skip) == "table" and skip or { [skip or -1] = true }
  local info = vim.fn.getwininfo(win)[1]
  if not info then
    return 0
  end
  local text = info.width - info.textoff
  local start = vim.api.nvim_win_call(win, function()
    return vim.fn.virtcol({ row + 1, "$" }) - vim.fn.winsaveview().leftcol
  end)
  if vim.wo[win].wrap and text > 0 then
    start = (start - 1) % text + 1
  end
  local used = start
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, { row, 0 }, { row, -1 }, { details = true })) do
    local d = m[4]
    if d.virt_text and d.virt_text_pos == "eol" and not skip[d.ns_id] then
      used = used + width(d.virt_text) + 1
    end
  end
  return text - 1 - used
end

-- chunks cut to room cells, the last one kept ending in "…"; nil when not even that fits.
function M.fit(chunks, room)
  if width(chunks) <= room then
    return chunks
  end
  if room < 2 then
    return nil
  end
  local out, used = {}, 0
  for _, c in ipairs(chunks) do
    local w = vim.api.nvim_strwidth(c[1])
    if used + w < room then
      out[#out + 1] = c
      used = used + w
    else
      local keep = room - 1 - used
      local text = ""
      for _, ch in ipairs(vim.fn.split(c[1], "\\zs")) do
        if vim.api.nvim_strwidth(text .. ch) > keep then
          break
        end
        text = text .. ch
      end
      -- A wide character can leave a cell over: a space keeps the "…" in the last free cell.
      text = text .. (" "):rep(keep - vim.api.nvim_strwidth(text))
      out[#out + 1] = { text .. "…", c[2] }
      break
    end
  end
  return out
end

-- Where the window that shows buf is: the current one, else the first one.
function M.win(buf)
  if vim.api.nvim_get_current_buf() == buf then
    return vim.api.nvim_get_current_win()
  end
  local win = vim.fn.bufwinid(buf)
  return win ~= -1 and win or nil
end

return M
