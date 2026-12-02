-- The column between windows. Between two file windows side by side it is a thin line in the
-- frame line colour on the editor colour (WinSeparator:NimbleSplitEdge and a local vert:│, as
-- drawn in Split). The column between a file window and a sidebar on its right that marks its
-- current row in its first column (the outline, the test sidebar) is in the editor colour, not
-- the bar colour, so the sidebar's own background starts right at its mark. Such a sidebar sets
-- w:nimble_open_edge. Elsewhere the column keeps the bar colour of WinSeparator. The column
-- belongs to the window on its left, which gets the entry.
local M = {}

M.entry = "WinSeparator:NimbleOpenEdge"
M.split_entry = "WinSeparator:NimbleSplitEdge"
M.line = "│"

local function split(win)
  return vim.api.nvim_win_get_config(win).relative == ""
end

-- A file window: not a sidebar, a list, a terminal or a diff pane (the diff viewer draws its own).
local function file(win)
  return vim.bo[vim.api.nvim_win_get_buf(win)].buftype == "" and not vim.wo[win].diff
end

-- What starts right after win's separator column: "open" for a window that asks for the editor
-- colour, "file" for a file window beside a file window, else nil.
local function edge(win, wins)
  local pos = vim.api.nvim_win_get_position(win)
  local top, bottom = pos[1], pos[1] + vim.api.nvim_win_get_height(win)
  local col = pos[2] + vim.api.nvim_win_get_width(win) + 1
  local found
  for _, other in ipairs(wins) do
    local o = vim.api.nvim_win_get_position(other)
    if other ~= win and o[2] == col and o[1] < bottom and top < o[1] + vim.api.nvim_win_get_height(other) then
      if vim.w[other].nimble_open_edge then
        return "open"
      elseif file(other) and file(win) then
        found = "file"
      end
    end
  end
  return found
end

local function set(win, name, value)
  if vim.wo[win][name] ~= value then
    vim.api.nvim_set_option_value(name, value, { scope = "local", win = win })
  end
end

-- win's local 'fillchars' with vert set to char.
local function vert(win, char)
  local parts = vim.tbl_filter(function(part)
    return part:match("^vert:") == nil
  end, vim.split(vim.wo[win].fillchars, ",", { trimempty = true }))
  parts[#parts + 1] = "vert:" .. char
  return table.concat(parts, ",")
end

function M.update()
  local wins = vim.tbl_filter(split, vim.api.nvim_tabpage_list_wins(0))
  for _, win in ipairs(wins) do
    local parts = vim.tbl_filter(function(part)
      return part ~= M.entry and part ~= M.split_entry
    end, vim.split(vim.wo[win].winhighlight, ",", { trimempty = true }))
    local kind = edge(win, wins)
    if kind == "open" then
      parts[#parts + 1] = M.entry
    elseif kind == "file" then
      parts[#parts + 1] = M.split_entry
    end
    set(win, "winhighlight", table.concat(parts, ","))
    -- A diff pane keeps the line the diff viewer gave it.
    if kind == "file" then
      set(win, "fillchars", vert(win, M.line))
      vim.w[win].nimble_split_line = true
    elseif vim.w[win].nimble_split_line and not vim.wo[win].diff then
      set(win, "fillchars", vert(win, vim.go.fillchars:match("vert:([^,]+)") or " "))
      vim.w[win].nimble_split_line = nil
    end
  end
end

function M.setup()
  local queued = false
  local function queue()
    if not queued then
      queued = true
      vim.schedule(function()
        queued = false
        M.update()
      end)
    end
  end
  local group = vim.api.nvim_create_augroup("nimblevim.separator", { clear = true })
  local desc = "The line between two files, the editor colour between a file and a sidebar that marks its rows"
  vim.api.nvim_create_autocmd({ "WinNew", "WinClosed", "WinResized", "VimResized", "TabEnter", "BufWinEnter" }, {
    group = group,
    desc = desc,
    callback = queue,
  })
  vim.api.nvim_create_autocmd("OptionSet", { group = group, pattern = "diff", desc = desc, callback = queue })
end

return M
