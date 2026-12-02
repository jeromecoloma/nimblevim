-- editor.completion with only the Nimble editor modules on: the menu, the seed's Tab behaviour and
-- the snippets in snippets/.
local t = require("e2e.helper")

t.check("lazy.nvim installed everything", t.wait_lazy())

local dir = vim.fn.stdpath("cache") .. "/completion-test"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")

local function line()
  return vim.api.nvim_get_current_line()
end

local function cmp()
  return require("cmp")
end

-- Types keys and stays in Insert mode, running each step once its `ready(ms since the last step)`
-- holds: a step checks what it sees and returns the keys to type next. Ends Insert mode after the
-- last step or on a timeout.
local function insert(keys, steps)
  local i, since, failed, busy = 1, vim.uv.now(), nil, false
  local function feed(s)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(s, true, false, true), "m", false)
  end
  local timer = assert(vim.uv.new_timer())
  timer:start(
    100,
    50,
    vim.schedule_wrap(function()
      local step = steps[i]
      -- A check can run the event loop, which would start this callback again inside itself.
      if not step or busy then
        return
      end
      busy = true
      local ok, ready = pcall(step.ready, vim.uv.now() - since)
      if ok and ready then
        i, since = i + 1, vim.uv.now()
        local ok_run, err = pcall(function()
          feed((step.run and step.run() or "") .. (steps[i] and "" or "<Esc>"))
        end)
        if not ok_run then
          failed, i = step.name .. ": " .. tostring(err), #steps + 1
          feed("<Esc>")
        end
      elseif vim.uv.now() - since > 10000 then
        failed, i = ("%s: timed out on line %q"):format(step.name, line()), #steps + 1
        feed("<Esc>")
      end
      busy = false
    end)
  )
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "mx!", false)
  timer:stop()
  timer:close()
  t.check("insert steps ran", failed == nil, failed)
end

-- The menu window, its first row, and the key row window under it.
local function look()
  local view = cmp().core.view.custom_entries_view
  local win = view.entries_win.win
  local out = {}
  if win and vim.api.nvim_win_is_valid(win) then
    local config = vim.api.nvim_win_get_config(win)
    out.border = config.border
    out.first = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, 1, false)[1]
    out.menu_bottom = vim.api.nvim_win_get_position(win)[1] + config.height + 1
    out.selected = vim.wo[win].cursorline
  end
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false)
    if w ~= win and vim.api.nvim_win_get_config(w).relative ~= "" and (lines[2] or ""):find("next", 1, true) then
      out.keys, out.keys_row = lines[2], vim.api.nvim_win_get_position(w)[1]
    end
  end
  return out
end

-- The menu's first row as drawn, cell by cell from its left border, the screen column of the word
-- being typed, and the corners of the key row's rule.
local function cells()
  local win = cmp().core.view.custom_entries_view.entries_win.win
  local pos = vim.api.nvim_win_get_position(win)
  local width = vim.api.nvim_win_get_width(win)
  local row = {}
  for c = pos[2], pos[2] + width + 1 do
    row[#row + 1] = (t.cell(pos[1] + 1, c) or {}).char or "?"
  end
  local l = look()
  return {
    row = row,
    width = width,
    word = vim.fn.screenpos(0, vim.fn.line("."), 1).col - 1,
    left = pos[2],
    rule = l.keys_row and { t.cell(l.keys_row, pos[2]).char, t.cell(l.keys_row, pos[2] + width + 1).char },
  }
end

local words = t.edit(dir .. "/words.txt")
vim.api.nvim_buf_set_lines(words, 0, -1, false, { "hello_world", "" })
vim.api.nvim_win_set_cursor(0, { 2, 0 })
local seen = {}
insert("i", {
  {
    name = "nvim-cmp loads on InsertEnter",
    ready = function()
      return package.loaded.cmp ~= nil
    end,
    run = function()
      return "he"
    end,
  },
  {
    name = "a typing pause",
    ready = function(ms)
      return ms >= 500
    end,
    run = function()
      return "l"
    end,
  },
  {
    name = "menu opens while typing",
    ready = function()
      return cmp().visible()
    end,
    run = function()
      seen.menu = true
      seen.look = look()
      seen.cells = cells()
      return "<Tab>"
    end,
  },
  {
    name = "Tab selects the next item",
    ready = function()
      return line() == "hello_world"
    end,
    run = function()
      seen.tab = true
      seen.selected = look().selected
      return "<S-Tab>"
    end,
  },
  {
    name = "Shift-Tab goes back",
    ready = function()
      return line() == "hel"
    end,
    run = function()
      seen.stab = true
      return ""
    end,
  },
  {
    name = "menu closed",
    ready = function()
      if cmp().visible() then
        cmp().close()
      end
      return not cmp().visible()
    end,
    run = function()
      seen.closed = look()
      return "<Tab>"
    end,
  },
  {
    name = "Tab after a word opens the menu",
    ready = function()
      return cmp().visible()
    end,
    run = function()
      seen.reopen = true
      cmp().close()
      return "<CR><Tab>"
    end,
  },
  {
    name = "Tab at the start of a line indents",
    ready = function()
      return vim.api.nvim_buf_get_lines(words, 2, 3, false)[1] == "  "
    end,
  },
})
t.check("the completion menu opens in Insert mode", seen.menu)
t.check("Tab selects the next item", seen.tab)
t.check("Shift-Tab selects the previous one", seen.stab)
t.check("Tab after a word with the menu closed opens it", seen.reopen)
local l = seen.look or {}
t.check(
  "the menu: the frame's border with no bottom edge",
  vim.deep_equal(l.border, require("nimblevim.ui.frame").border_without("bottom")),
  vim.inspect(l.border)
)
local icons = require("nimblevim.ui.icons")
local text_icon = icons.get("kind.text").glyph
t.check(
  "the kind's icon, the label, then the kind as a word, no source",
  l.first and l.first:match("^  " .. text_icon .. " hello_world%s+text%s*$"),
  l.first
)
local c = seen.cells or { row = {} }
t.check(
  "as drawn: two blank cells, the icon, a blank, the label",
  c.row[1] == "│" and c.row[2] == " " and c.row[3] == " " and c.row[4] == text_icon and c.row[5] == " "
    and c.row[6] == "h",
  vim.inspect(c)
)
t.check("the label lines up with the word being typed", c.left and c.left + 5 == c.word, vim.inspect(c))
t.check(
  "the kind word ends two cells before the border",
  c.width and c.row[c.width - 1] == "t" and c.row[c.width] == " " and c.row[c.width + 1] == " "
    and c.row[c.width + 2] == "│",
  vim.inspect(c)
)
t.check("the key row's rule joins the border", vim.deep_equal(c.rule, { "├", "┤" }), vim.inspect(c.rule))
local format = cmp().get_config().formatting.format
t.check("no ~ after a snippet's name", cmp().get_config().formatting.expandable_indicator == false)
local property = format({ completion_item = {} }, { abbr = "price", kind = "Property" })
t.check(
  "a property: its icon in the member colour, the label in the text colour, the kind muted",
  property.kind == " " .. icons.get("kind.property").glyph
    and property.kind_hl_group == "NimbleIconTeal"
    and property.abbr_hl_group == nil
    and vim.trim(property.menu) == "property"
    and property.menu_hl_group == "CmpItemKind",
  vim.inspect(property)
)
t.check(
  "a method: blue",
  format({ completion_item = {} }, { abbr = "inStock", kind = "Method" }).kind_hl_group == "NimbleIconBlue"
)
local colour = format({ completion_item = { documentation = "rgb(143, 214, 148)" } }, { abbr = "leaf", kind = "Color" })
t.check(
  "a Tailwind colour: a swatch in its colour",
  colour.kind == " " .. icons.get("markdown.swatch").glyph
    and t.hex(colour.kind_hl_group) == ("#%02x%02x%02x"):format(143, 214, 148),
  vim.inspect(colour)
)
t.check("a key row under the menu", l.keys and l.keys:find("tab next   enter accept", 1, true), l.keys)
t.check("right under it", l.keys_row == l.menu_bottom, vim.inspect(l))
t.check("the selected row is marked", seen.selected == true)
t.check("the key row closes with the menu", seen.closed and seen.closed.keys == nil, vim.inspect(seen.closed))
t.check("nvim-cmp loaded on InsertEnter", require("lazy.core.config").plugins["nvim-cmp"]._.loaded ~= nil)

local php = vim.api.nvim_get_runtime_file("snippets/php.snippets", true)
t.check(
  "the snippets come from this checkout",
  vim.list_contains(php, vim.fs.joinpath(t.repo, "snippets/php.snippets")),
  vim.inspect(php)
)

t.edit(dir .. "/Thing.php")
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "<?php", "" })
vim.api.nvim_win_set_cursor(0, { 2, 0 })
insert("i", {
  {
    name = "nvim-cmp is ready",
    ready = function()
      return package.loaded.cmp ~= nil
    end,
    run = function()
      return "pubf"
    end,
  },
  {
    name = "trigger typed",
    ready = function()
      return line() == "pubf"
    end,
    run = function()
      return ""
    end,
  },
  {
    name = "menu closed",
    ready = function()
      if cmp().visible() then
        cmp().close()
      end
      return not cmp().visible()
    end,
    run = function()
      return "<Tab>"
    end,
  },
  {
    name = "Tab expands the snippet",
    ready = function()
      return line() == "public function "
    end,
  },
})
t.check("a snippet from snippets/ expands on Tab", vim.api.nvim_get_current_line() == "public function ")

-- Completion sources reach nvim-cmp through lazy.nvim's spec merging, from any module or from
-- lua/user/plugins, also when the plugin list is re-read mid-session.
local function sources()
  return vim.tbl_map(function(s)
    return s.name
  end, cmp().get_config().sources)
end
t.check(
  "the default sources",
  vim.deep_equal(sources(), { "luasnip", "nvim_lsp", "nvim_lsp_signature_help", "buffer", "path" }),
  vim.inspect(sources())
)
vim.fn.writefile({
  "return {",
  '  { "hrsh7th/nvim-cmp", opts = function(_, o) table.insert(o.sources, { name = "nimble_test" }) end },',
  "}",
}, vim.fn.stdpath("config") .. "/lua/user/plugins/completion_test.lua")
local live, why = require("nimblevim.modules.live").add({})
t.check("lazy.nvim re-read the plugin list", live, why)
t.check(
  "a contributed source reaches nvim-cmp",
  t.wait(3000, function()
    return vim.list_contains(sources(), "nimble_test")
  end),
  vim.inspect(sources())
)
t.check("the default sources are kept", vim.list_contains(sources(), "luasnip"), vim.inspect(sources()))

-- The details box beside the menu: short docs still get the drawn width, 34 cells with the border.
cmp().register_source("nimble_docs", {
  complete = function(_, _, callback)
    callback({
      {
        label = "price",
        kind = 10,
        documentation = { kind = "markdown", value = "```php\npublic int $price\n```" },
      },
    })
  end,
})
t.edit(dir .. "/docs.txt")
cmp().setup.buffer({ sources = { { name = "nimble_docs" } } })
local details
insert("i", {
  {
    name = "nvim-cmp is ready for the docs",
    ready = function()
      return package.loaded.cmp ~= nil
    end,
    run = function()
      return "pri"
    end,
  },
  {
    name = "typed",
    ready = function()
      return line() == "pri"
    end,
    run = function()
      cmp().complete()
      return ""
    end,
  },
  {
    name = "the menu with the docs item",
    ready = function()
      return cmp().visible()
    end,
    run = function()
      cmp().select_next_item()
      return ""
    end,
  },
  {
    name = "the details box opens",
    ready = function()
      local win = cmp().core.view.docs_view.window.win
      if win and vim.api.nvim_win_is_valid(win) then
        details = vim.api.nvim_win_get_config(win)
        return true
      end
    end,
  },
})
t.check("the details box is 34 cells wide with its border", details and details.width == 32, vim.inspect(details))
