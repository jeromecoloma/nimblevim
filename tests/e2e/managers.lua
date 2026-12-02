-- The plugin manager (:Lazy) and tool installer (:Mason) windows as drawn (Lazy, Mason): the size
-- and place at 150x42, the frame's square border on the window's fill, the fading backdrop, words
-- instead of icons, and the selected row with its bar.
local t = require("e2e.helper")

local ok, pending = t.wait_lazy()
t.check("plugins installed", ok, pending)
vim.o.columns, vim.o.lines = 150, 42
local pal = require("nimblevim.theme.palette")
local mark = require("nimblevim.ui.mark")

local function window(ft)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == ft then
      return win
    end
  end
end

-- No Nerd Font glyphs or icon bullets in the text.
local function icons(buf)
  local found = {}
  for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    for _, ch in ipairs(vim.fn.split(line, "\\zs")) do
      local code = vim.fn.char2nr(ch)
      if (code >= 0xE000 and code <= 0xF8FF) or code >= 0xF0000 or vim.list_contains({ "●", "○", "➜", "★", "◍" }, ch) then
        found[#found + 1] = ch
      end
    end
  end
  return found
end

local function look(ft, open, size, line)
  open()
  t.check(
    ft .. " opens",
    t.wait(5000, function()
      local win = window(ft)
      return win and vim.list_contains(mark.windows(), win)
    end)
  )
  local win = window(ft)
  local cfg = vim.api.nvim_win_get_config(win)
  local pos = vim.api.nvim_win_get_position(win)
  t.check(
    ft .. ": the drawn size and place",
    cfg.width == size.width and cfg.height == size.height and pos[1] == size.row and pos[2] == size.col,
    vim.inspect({ cfg.width, cfg.height, pos })
  )
  local shared = require("nimblevim.ui.frame").border
  t.check(ft .. ": the frame's border", vim.deep_equal(cfg.border, shared), vim.inspect(cfg.border))
  local ok, bad = t.border(t.outer(win), pal.border, pal.bg)
  t.check(ft .. ": the border on the window's fill", ok, bad)
  local dim = window(ft .. "_backdrop")
  t.check(ft .. ": the backdrop at the frames' strength", dim and vim.wo[dim].winblend == require("nimblevim.ui.frame").blend)
  t.check(ft .. ": the selected row look", vim.wo[win].cursorline and vim.wo[win].winhighlight:find("CursorLine:" .. line .. ",", 1, true) or vim.endswith(vim.wo[win].winhighlight, "CursorLine:" .. line), vim.wo[win].winhighlight)
  local buf = vim.api.nvim_win_get_buf(win)
  t.wait(5000, function()
    return #vim.api.nvim_buf_get_lines(buf, 0, -1, false) > 8
  end)
  local found = icons(buf)
  t.check(ft .. ": no icons", #found == 0, table.concat(found, " "))
  return win
end

local lazy = look("lazy", function()
  -- lazy.nvim opens no window without a UI; this nvim is headless.
  local config = require("lazy.core.config")
  local headless = config.headless
  config.headless = function()
    return false
  end
  require("lazy").show()
  config.headless = headless
end, { row = 4, col = 5, width = 138, height = 32 }, "Visual")
local text = ""
t.wait(5000, function()
  text = table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(lazy), 0, -1, false), "\n")
  return text:find("Total:", 1, true) ~= nil
end)
t.check("lazy: the pills, then the total", text:find("^%s*\n   lazy%.nvim   Install %(I%)") and text:find("\n  Total: %d+ plugins"), text:sub(1, 200))
t.check("lazy: a load reason as words, two spaces from the time", text:find("%d+%.%d+ms  start ") ~= nil, text)
t.check("lazy: load times dimmed", vim.wo[lazy].winhighlight:find("Bold:LazyComment", 1, true))
t.check("lazy: names 4 cells in, on the cursor row too", vim.wo[lazy].conceallevel > 0 and vim.wo[lazy].concealcursor == "n")
t.check("lazy: the pill on the leaf", t.hex("LazyH1", "bg") == pal.leaf and t.hex("LazyButton", "bg") == pal.bg_deep)

-- As drawn: the buttons right under the border, the first plugin selected, reason words and the
-- names of plugins not loaded muted, the key alone lit in a button, the selected name bright.
local managers = require("nimblevim.ui.managers")
local lbuf = vim.api.nvim_win_get_buf(lazy)
local lines = vim.api.nvim_buf_get_lines(lbuf, 0, -1, false)
t.wait(3000, function()
  return vim.fn.line("w0", lazy) == 2
end)
local cur = vim.api.nvim_win_get_cursor(lazy)[1]
t.check("lazy: the view starts on the buttons", vim.fn.line("w0", lazy) == 2 and lines[2]:find("lazy.nvim", 1, true), vim.fn.line("w0", lazy))
t.check("lazy: the first plugin selected", lines[cur]:find("^     %S") and not table.concat(lines, "\n", 1, cur - 1):find("\n     %S"), cur)
local function colours(row, group)
  return vim.tbl_filter(function(c)
    return c[3] == group
  end, managers.lazy_colours(lazy, row - 1))
end
local pills = colours(2, "NimbleLazyButton")
t.check(
  "lazy: a button's parentheses plain, its key lit",
  #pills > 0 and lines[2]:sub(pills[1][1] + 1, pills[1][2]) == "(" and lines[2]:sub(pills[2][1] + 1, pills[2][2]) == ")",
  vim.inspect(pills)
)
t.check("lazy: plain parentheses on the button", t.hex("NimbleLazyButton", "bg") == pal.bg_deep and t.hex("NimbleLazyButton", "fg") == pal.fg)
local name = lines[cur]:match("^     (%S+)")
local sel = colours(cur, "NimbleSelect")
t.check("lazy: the selected name bright and bold", sel[1] and lines[cur]:sub(sel[1][1] + 1, sel[1][2]) == name, vim.inspect(sel))
local reason, dim
for i, l in ipairs(lines) do
  if l:find("^     %S") and i ~= cur then
    local words = colours(i, "LazyComment")
    for _, c in ipairs(words) do
      local text = l:sub(c[1] + 1, c[2])
      if text:find("^ ?%l+ $") then
        reason = reason or text
      elseif c[1] == 5 then
        dim = dim or text
      end
    end
  end
end
t.check("lazy: the word of a load reason muted", reason ~= nil)
local notloaded = vim.iter(require("lazy").plugins()):find(function(p)
  return not p._.loaded
end)
t.check("lazy: the name of a plugin not loaded muted", notloaded == nil or dim ~= nil, notloaded and notloaded.name)
t.check("lazy: no scrolloff to pull the view back", vim.wo[lazy].scrolloff == 0)
vim.api.nvim_win_close(lazy, true)

local mason = look("mason", function()
  vim.cmd("Mason")
end, { row = 4, col = 32, width = 84, height = 31 }, "NimbleSelect")
t.check("mason: the header right under the border", vim.wo[mason].winbar == "" and vim.fn.line("w0", mason) == 1)
t.check("mason: names 4 cells in", vim.wo[mason].conceallevel > 0 and vim.wo[mason].concealcursor == "n")
local gap = vim.api.nvim_get_namespaces()["nimblevim.managers.mason"]
t.check(
  "mason: a blank row between the link and the tabs",
  t.wait(5000, function()
    local marks = vim.api.nvim_buf_get_extmarks(vim.api.nvim_win_get_buf(mason), gap, 0, -1, { details = true })
    if #marks ~= 1 or not marks[1][4].virt_lines then
      return false
    end
    local line = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(mason), marks[1][2], marks[1][2] + 1, false)[1]
    return line:find("mason.nvim", 1, true) ~= nil
  end)
)
t.check("mason: notes muted, not italic", vim.wo[mason].winhighlight:find("Comment:MasonMuted", 1, true))
t.check("mason: the header on the selection colour", t.hex("MasonHeader", "bg") == pal.selection)
vim.api.nvim_win_close(mason, true)
