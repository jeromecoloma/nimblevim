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
