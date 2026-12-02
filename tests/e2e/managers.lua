-- The plugin manager (:Lazy) and tool installer (:Mason) windows as drawn (IconLazy, IconMason): the
-- size and place at 150x42, the frame's square border on the window's fill, the fading backdrop,
-- the kit's icons (marks, load reasons, headings, languages) and the selected row with its bar.
local t = require("e2e.helper")
local kit = require("nimblevim.ui.icons")
local function glyph(name)
  return kit.get(name).glyph
end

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

-- Nerd Font glyphs and bullets in the text that are not the kit's.
local function icons(buf)
  local found = {}
  local ours = {}
  for _, role in ipairs(kit.roles) do
    ours[role.glyph] = true
  end
  for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    for _, ch in ipairs(vim.fn.split(line, "\\zs")) do
      local code = vim.fn.char2nr(ch)
      local glyph_ = (code >= 0xE000 and code <= 0xF8FF) or code >= 0xF0000
      if (glyph_ and not ours[ch]) or vim.list_contains({ "●", "○", "➜", "★", "◍" }, ch) then
        found[#found + 1] = ch
      end
    end
  end
  return found
end

-- The inline marks Nimble placed on a row (0-based): { col, text, groups }.
local placed = vim.api.nvim_get_namespaces()["nimblevim.managers.marks"]
local function inline(buf, row)
  local out = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, placed, { row, 0 }, { row, -1 }, { details = true })) do
    if m[4].virt_text_pos == "inline" then
      for _, chunk in ipairs(m[4].virt_text) do
        out[#out + 1] = { col = m[3], text = chunk[1], hl = chunk[2] }
      end
    end
  end
  return out
end

-- Whether the cursor 'guicursor' gives mode (n, c, ...) is hidden: its group has blend 100.
local function hidden(value, mode)
  local group
  for _, entry in ipairs(vim.split(value, ",", { plain = true })) do
    local modes, args = entry:match("^([^:]+):(.+)$")
    if modes and vim.list_contains(vim.split(modes, "-", { plain = true }), mode) then
      group = args:match("%-(%u[%w/]*)$")
    end
  end
  return group ~= nil and vim.api.nvim_get_hl(0, { name = group }).blend == 100
end

local function look(ft, open, size, line)
  local before = vim.o.guicursor
  open()
  t.check(
    ft .. " opens",
    t.wait(5000, function()
      local win = window(ft)
      return win and vim.list_contains(mark.windows(), win)
    end)
  )
  local win = window(ft)
  -- The start screen's own entry goes while another window has focus.
  local without = before:gsub(",n%-v:block%-NimbleStartCursor$", "")
  t.check(
    ft .. ": no terminal cursor while it has focus",
    vim.api.nvim_get_current_win() == win
      and vim.o.guicursor == without .. ",n-v:block-NimbleMarkCursor"
      and hidden(vim.o.guicursor, "n"),
    vim.o.guicursor
  )
  local typed
  local watch = vim.on_key(function(key)
    if key == "x" then
      typed = { mode = vim.api.nvim_get_mode().mode, guicursor = vim.o.guicursor }
    end
  end)
  t.keys(":x<C-u><Esc>")
  vim.on_key(nil, watch)
  t.check(
    ft .. ": the command line shows its cursor",
    typed and typed.mode == "c" and not hidden(typed.guicursor, "c") and vim.api.nvim_get_current_win() == win,
    vim.inspect(typed)
  )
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
  t.check(ft .. ": only the kit's icons", #found == 0, table.concat(found, " "))
  return win, before
end

local function closed(ft, win, before)
  vim.api.nvim_win_close(win, true)
  t.check(
    ft .. ": closed, the cursor is as it was",
    t.wait(1000, function()
      return vim.o.guicursor == before
    end),
    vim.o.guicursor
  )
end

local lazy, lazy_cursor = look("lazy", function()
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
t.check(
  "lazy: a load reason's icon two spaces from the time, start shown once",
  text:find("%d+%.%d+ms  " .. glyph("reason.start") .. " start\n") ~= nil,
  text
)
t.check(
  "lazy: other reasons keep their word",
  text:find("  " .. glyph("reason.event") .. " event %u") ~= nil and text:find("  " .. glyph("ui.plugin") .. " plugin %S") ~= nil,
  text
)
t.check("lazy: loaded and not loaded marks, 4 cells in", text:find("\n    " .. glyph("mark.present") .. " %S") and text:find("\n    " .. glyph("mark.absent") .. " %S"), text)
local title = vim.api.nvim_win_get_config(lazy).title
t.check(
  "lazy: the package icon and the name in the window edge",
  title and vim.api.nvim_win_get_config(lazy).title_pos == "left" and title[1][1] == "─" and title[3][1] == glyph("ui.plugin") .. " " and title[4][1] == "lazy.nvim ",
  vim.inspect(title)
)
t.check("lazy: load times dimmed", vim.wo[lazy].winhighlight:find("Bold:LazyComment", 1, true))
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
local function first_plugin()
  for i, l in ipairs(lines) do
    if managers.lazy_plugin(l) then
      return i
    end
  end
end
t.check("lazy: the first plugin selected", cur == first_plugin(), cur)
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
t.check("lazy: the button's key bold", #colours(2, "NimbleKey") > 0 and t.hex("NimbleKey") == pal.type)
local at = managers.lazy_plugin(lines[cur])
local name = lines[cur]:sub(at + 1):match("^%S+")
local sel = colours(cur, "NimbleSelect")
t.check("lazy: the selected name bright and bold", sel[1] and lines[cur]:sub(sel[1][1] + 1, sel[1][2]) == name, vim.inspect(sel))
t.check("lazy: the marks not bold", not vim.api.nvim_get_hl(0, { name = "LazySpecial", link = false }).bold)
local reason, dim, leaf, absent, start_icon
for i, l in ipairs(lines) do
  local col, loaded = managers.lazy_plugin(l)
  if col and i ~= cur then
    local marks = colours(i, loaded and "NimbleIconLeaf" or "NimbleIconMuted")
    if marks[1] and marks[1][1] == 4 and marks[1][2] == col - 1 then
      if loaded then
        leaf = true
      else
        absent = true
      end
    end
    for _, c in ipairs(colours(i, "LazyComment")) do
      local text = l:sub(c[1] + 1, c[2])
      if text:find("^%l+ $") then
        reason = reason or text
      elseif c[1] == col then
        dim = dim or text
      end
    end
    for _, c in ipairs(colours(i, "NimbleIconTeal")) do
      start_icon = start_icon or l:sub(c[1] + 1, c[2]) == glyph("reason.start")
    end
  end
end
t.check("lazy: a loaded mark in leaf green", leaf)
t.check("lazy: the word of a load reason muted", reason ~= nil)
t.check("lazy: the start icon in its teal", start_icon)
local notloaded = vim.iter(require("lazy").plugins()):find(function(p)
  return not p._.loaded
end)
t.check("lazy: the name of a plugin not loaded muted, its mark too", notloaded == nil or (dim ~= nil and absent), notloaded and notloaded.name)
local heading
t.wait(3000, function()
  for i, l in ipairs(vim.api.nvim_buf_get_lines(lbuf, 0, -1, false)) do
    if l:find("^  Loaded %(%d+%)$") then
      local marks = inline(lbuf, i - 1)
      heading = #marks == 2 and marks[1].col == 2 and marks[1].text == glyph("mark.present") .. " " and marks[1].hl == "NimbleIconMuted" and marks[2].col == 8 and marks[2].text == " "
      return true
    end
  end
end)
t.check("lazy: the Loaded heading's icon, muted, and two spaces before its count", heading)
t.check("lazy: no scrolloff to pull the view back", vim.wo[lazy].scrolloff == 0)
closed("lazy", lazy, lazy_cursor)

local mason, mason_cursor = look("mason", function()
  vim.cmd("Mason")
end, { row = 4, col = 32, width = 84, height = 31 }, "NimbleSelect")
t.check("mason: the header right under the border", vim.wo[mason].winbar == "" and vim.fn.line("w0", mason) == 1)
local mbuf = vim.api.nvim_win_get_buf(mason)
t.check(
  "mason: a blank row between the link and the tabs",
  t.wait(5000, function()
    local marks = vim.tbl_filter(function(m)
      return m[4].virt_lines ~= nil
    end, vim.api.nvim_buf_get_extmarks(mbuf, placed, 0, -1, { details = true }))
    if #marks ~= 1 then
      return false
    end
    local line = vim.api.nvim_buf_get_lines(mbuf, marks[1][2], marks[1][2] + 1, false)[1]
    return line:find("mason-org/mason.nvim", 1, true) ~= nil
  end)
)
local function row_with(pattern)
  for i, l in ipairs(vim.api.nvim_buf_get_lines(mbuf, 0, -1, false)) do
    if l:find(pattern) then
      return i - 1, l
    end
  end
end
local header = inline(mbuf, (row_with("mason%.nvim v")))
t.check(
  "mason: the tools icon in the header pill, not bold",
  header[1] and header[1].text == glyph("ui.tools") and vim.deep_equal(header[1].hl, { "Visual", "NimbleIconMuted" }) and header[2].text == " ",
  vim.inspect(header)
)
local frow, fline = row_with("Language Filter:")
local filter = inline(mbuf, frow)
t.check("mason: the filter icon before Language Filter", filter[1] and filter[1].text == glyph("ui.filter") .. " " and filter[1].col == fline:find("Language", 1, true) - 1, vim.inspect(filter))
local irow = row_with("^%s+Installed$")
local installed = irow and inline(mbuf, irow)
t.check(
  "mason: the Installed heading's icon, muted, then two spaces",
  installed and installed[1].text == glyph("mark.present") .. " " and installed[1].hl == "NimbleIconMuted" and installed[2].text == " ",
  vim.inspect(installed)
)
local prow, pline = row_with("^    " .. vim.pesc(glyph("mark.present")) .. " %S")
if prow then
  local name = pline:match("^    %S+ (%S+)")
  local marks = inline(mbuf, prow)
  local language = managers.language(name)
  t.check(
    "mason: an installed tool's mark in leaf green and its language icon",
    marks[1].text == glyph("mark.present") and marks[1].hl == "NimbleIconLeaf" and marks[2].text == (language and language.glyph .. " " or "  "),
    vim.inspect({ name, marks })
  )
end
t.check("mason: intelephense takes the php icon", managers.language("intelephense") == kit.get("file.php"))
t.check("mason: vtsls takes the TypeScript icon", managers.language("vtsls") == kit.get("file.ts"))
t.check("mason: prettier, of many languages, none", managers.language("prettier") == nil)
t.check("mason: the active tab blue", t.hex("MasonHighlightBlockBold", "bg") == pal.func and t.hex("MasonHighlightBlockBold") == pal.bg_deep)
t.check("mason: notes muted, not italic", vim.wo[mason].winhighlight:find("Comment:MasonMuted", 1, true))
t.check("mason: the header on the selection colour", t.hex("MasonHeader", "bg") == pal.selection)
closed("mason", mason, mason_cursor)
