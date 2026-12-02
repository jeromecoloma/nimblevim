-- Run with: make test
-- Where the finder's windows go in the shared frame (ui/picker.lua), and the sizes lazy.nvim and
-- Mason get (ui/managers.lua), under nvim --clean.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

local frame = require("nimblevim.ui.frame")
local picker = require("nimblevim.ui.picker")
local managers = require("nimblevim.ui.managers")

local screen = { columns = 150, lines = 42, cursor = { row = 0, col = 0 } }
local function same(a, b)
  return vim.deep_equal(a, b), vim.inspect(a)
end
local function rect(row, col, width, height)
  return { row = row, col = col, width = width, height = height }
end
local function laid(shape, preview)
  local width, height, side = picker.frame_size(shape, preview, screen)
  local l = frame.layout(
    {
      width = width,
      height = height,
      side = side,
      divider = true,
      title = "T",
      count = "",
      field = true,
      keys = picker.keys,
    },
    screen
  )
  return { frame = { layout = l }, shape = shape, want_preview = preview }, l
end

-- FinderPadded: frame cols 14-135, rows 5-36; list pane 52 wide inside, the divider at col 67,
-- preview from col 68.
local side, l = laid("side", true)
check("Find files: the frame as drawn", same(l.outer, rect(5, 14, 122, 32)))
local p = picker.places(side)
check("the field: from col 17 to 64", same(p.prompt, rect(8, 17, 48, 1)))
check("the list: under the field, as wide as the pane", same(p.results, rect(10, 15, 52, 24)))
check("the divider after it", l.divider == 67)
check("the preview area: right of the list, whole height", same(p.block, rect(6, 68, 67, 30)))
check("the code: 4 cells in, from the third row", same(p.preview, rect(8, 72, 59, 28)))
check("the path row: first row, 4 cells in", same(p.path, { line = 0, pad = 4 }))
check("the rule ends at the pane's last cell", p.rule == nil and l.rule.width == 52, p.rule)
check("the count ends 3 cells before the preview", l.header.col + l.header.width - l.pad - 1 == 64)

-- Grep: frame rows 4-37; six result rows, a blank, the preview block to the rule.
local stacked
stacked, l = laid("stacked", true)
check("Search text: the frame as drawn", same(l.outer, rect(4, 14, 122, 34)))
p = picker.places(stacked)
check("the field spans the frame", same(p.prompt, rect(7, 17, 116, 1)))
check("six result rows", same(p.results, rect(9, 15, 120, 6)))
check("a blank row under the list, then a rule", p.rule == 16)
check("the preview block: under the rule, down to the key row's rule", same(p.block, rect(17, 15, 120, 18)))
check("the code: 15 rows, after the path row and a blank row", same(p.preview, rect(19, 15, 120, 15)))
check("the path row: first row, under the padding", same(p.path, { line = 0, pad = 2 }))
check("the rule under the block", l.rule.row == 35 and l.keys.row == 36)

-- No previewer (buffers): the list alone in a narrower frame.
local plain
plain, l = laid("side", false)
check("a list without a preview is narrower", same(l.outer, rect(5, 34, 82, 32)))
p = picker.places(plain)
check("and has no preview", p.preview == nil and p.block == nil and same(p.results, rect(10, 35, 80, 24)))

-- A narrow screen drops the preview of the side shape.
local _, _, narrow = picker.frame_size("side", true, { columns = 100, lines = 28 })
check("a 100 column screen has no side preview", narrow == nil)

-- lazy.nvim and Mason take fractions; their floor() lands on the drawn inner size.
local function floor(f, whole)
  return math.floor(whole * f)
end
check(
  "lazy.nvim: 138 x 32 inside its border",
  floor(managers.lazy.size.width, 150) == 138 and floor(managers.lazy.size.height, 42) == 32
)
check("Mason: 84 x 31 inside its border", floor(managers.mason.width, 150) == 84 and floor(managers.mason.height, 42) == 31)
check("lazy.nvim and Mason dim like the frames", managers.lazy.backdrop == frame.blend and managers.mason.backdrop == frame.blend)
local kit = require("nimblevim.ui.icons")
local function glyph(name)
  return kit.get(name).glyph
end
check(
  "Mason's marks are the kit's",
  vim.deep_equal(managers.mason.icons, { package_installed = glyph("mark.present"), package_pending = glyph("mark.pending"), package_uninstalled = glyph("mark.absent") })
)
local li = managers.lazy.icons
check("lazy.nvim's marks are the kit's", li.loaded == glyph("mark.present") and li.not_loaded == glyph("mark.absent"))
check(
  "lazy.nvim's reasons: the kit's icon, then the word",
  li.event == " " .. glyph("reason.event") .. " event"
    and li.ft == " " .. glyph("reason.filetype") .. " ft"
    and li.cmd == " " .. glyph("reason.command") .. " cmd"
    and li.source == " " .. glyph("reason.source") .. " source"
    and li.require == " " .. glyph("reason.require") .. " require"
    and li.plugin == " " .. glyph("ui.plugin") .. " plugin",
  vim.inspect(li)
)
check("lazy.nvim's start: its icon alone", li.start == " " .. glyph("reason.start"))
check("lazy.nvim's other reasons: words", li.keys == " keys" and li.init == " init" and li.runtime == " runtime" and li.import == " import")
local others = {}
for _, k in ipairs({ "config", "debug", "favorite", "lazy", "task" }) do
  others[#others + 1] = li[k]
end
check("no other icons", table.concat(others) == "" and table.concat(li.list) == "----", vim.inspect(li))

-- Search text in files: the preview shows the match on its sixth row of fifteen, as drawn, where
-- Telescope centres it.
vim.o.columns, vim.o.lines = 150, 42
local pbuf = vim.api.nvim_create_buf(false, true)
local text = {}
for i = 1, 100 do
  text[i] = "line " .. i
end
vim.api.nvim_buf_set_lines(pbuf, 0, -1, false, text)
local pwin = vim.api.nvim_open_win(pbuf, false, { relative = "editor", row = 5, col = 5, width = 60, height = 15 })
vim.w[pwin].nimble_match_third = true
vim.api.nvim_win_set_cursor(pwin, { 50, 0 })
vim.api.nvim_win_call(pwin, function()
  vim.cmd("normal! zz")
end)
picker.place_match(pwin)
check("the match on the sixth row", vim.fn.line("w0", pwin) == 45, vim.fn.line("w0", pwin))
vim.api.nvim_win_set_cursor(pwin, { 3, 0 })
picker.place_match(pwin)
check("near the top, the file from its first line", vim.fn.line("w0", pwin) == 1, vim.fn.line("w0", pwin))
