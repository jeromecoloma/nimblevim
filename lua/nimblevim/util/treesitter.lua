-- nvim-treesitter (main branch): parser installs, highlighting and indent per filetype, and the
-- grow / shrink selection that main no longer has. Checked against nvim-treesitter ff9ed123.
local M = {}

local NO_INDENT = { dart = true }
-- Parsers whose queries need another language's queries to be complete.
local ALSO = { blade = { "html", "php_only" } }
local WAIT_MS = 10 * 60 * 1000

local warned = {}

local function warn(msg)
  if warned[msg] then
    return
  end
  warned[msg] = true
  local function show()
    vim.schedule(function()
      vim.notify("Nimble Vim: " .. msg, vim.log.levels.WARN)
    end)
  end
  -- During a start, before ui.messages loads on VeryLazy, a message would wait at a Press ENTER prompt.
  if vim.g.did_very_lazy or #vim.api.nvim_list_uis() == 0 then
    show()
  else
    vim.api.nvim_create_autocmd("User", { pattern = "VeryLazy", once = true, callback = show })
  end
end

-- True when the tree-sitter command can be run. Mason's bin folder is put on PATH if it has it.
function M.cli()
  if vim.fn.executable("tree-sitter") == 1 then
    return true
  end
  local ok, settings = pcall(require, "mason.settings")
  local root = ok and settings.current.install_root_dir or vim.fn.stdpath("data") .. "/mason"
  local bin = vim.fs.joinpath(root, "bin")
  if vim.fn.executable(vim.fs.joinpath(bin, "tree-sitter")) == 1 then
    local sep = vim.fn.has("win32") == 1 and ";" or ":"
    vim.env.PATH = bin .. sep .. vim.env.PATH
    return true
  end
  return false
end

function M.attach(buf)
  if not vim.api.nvim_buf_is_loaded(buf) or vim.bo[buf].filetype == "" then
    return
  end
  local ft = vim.bo[buf].filetype
  local lang = vim.treesitter.language.get_lang(ft)
  if not (lang and vim.treesitter.language.add(lang)) then
    return
  end
  local ok, err = pcall(function()
    if not vim.treesitter.highlighter.active[buf] and vim.treesitter.query.get(lang, "highlights") then
      vim.treesitter.start(buf, lang)
    end
    if not NO_INDENT[ft] and vim.treesitter.query.get(lang, "indents") then
      vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
  end)
  if not ok then
    warn(("syntax highlighting for %s could not start: %s"):format(lang, err))
  end
end

local function attach_all()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    M.attach(buf)
  end
end

local function missing(langs)
  local have = require("nvim-treesitter").get_installed()
  local out, seen = {}, {}
  local function add(lang)
    if not seen[lang] and not vim.list_contains(have, lang) then
      seen[lang] = true
      out[#out + 1] = lang
    end
    for _, extra in ipairs(ALSO[lang] or {}) do
      if not seen[extra] then
        add(extra)
      end
    end
  end
  for _, lang in ipairs(langs or {}) do
    add(lang)
  end
  return out
end

local queue = {}
local timer ---@type uv.uv_timer_t?

local function install(langs)
  require("nvim-treesitter").install(langs, { summary = true }):await(function()
    vim.schedule(function()
      -- A file opened while the install ran left "no query" for its language in Neovim's cache.
      pcall(function()
        vim.treesitter.query.get:clear()
      end)
      attach_all()
    end)
  end)
end

local CANNOT_RUN =
  "syntax parsers were not built: the tree-sitter command does not run here. :checkhealth nimblevim says why."

-- Tries the tree-sitter command first (a build for a newer glibc fails there), without waiting for it.
local function run()
  local langs = queue
  queue = {}
  local ok = pcall(
    vim.system,
    { "tree-sitter", "--version" },
    {},
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        return warn(CANNOT_RUN)
      end
      install(langs)
    end)
  )
  if not ok then
    warn(CANNOT_RUN)
  end
end

local NO_CLI = "syntax parsers were not installed: the tree-sitter command is missing."

-- Installs the parsers that are not there yet. Without the tree-sitter command it waits for Mason
-- to install tree-sitter-cli (editor.lsp installs every module's tools), then gives up with a message.
function M.install(langs)
  langs = missing(langs)
  if #langs == 0 then
    return
  end
  vim.list_extend(queue, langs)
  if timer then
    return
  end
  if M.cli() then
    return run()
  end
  if not require("nimblevim.modules").running("editor.lsp") then
    queue = {}
    return warn(
      NO_CLI
        .. " Switch on editor.lsp so Mason installs tree-sitter-cli, or install tree-sitter-cli 0.26.1 or later yourself, then restart."
    )
  end
  local waited = 0
  timer = assert(vim.uv.new_timer())
  timer:start(2000, 2000, function()
    waited = waited + 2000
    vim.schedule(function()
      if not timer then
        return
      end
      local ready = M.cli()
      if ready or waited >= WAIT_MS then
        timer:stop()
        timer:close()
        timer = nil
        if ready then
          return run()
        end
        queue = {}
        warn(NO_CLI .. " Mason has not installed tree-sitter-cli; check :Mason, then restart.")
      end
    end)
  end)
end

-- Runs fn(opts) again with nvim-treesitter's newly merged opts after lazy.nvim re-reads the spec,
-- as it does when a module is switched on live. Checked against lazy.nvim 85c7ff3.
local function on_spec_change(fn)
  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("nimblevim.syntax.spec", { clear = true }),
    pattern = "LazyPlugins",
    callback = function()
      local plugin = require("lazy.core.config").plugins["nvim-treesitter"]
      if plugin and plugin._.loaded then
        plugin._.cache = nil
        fn(require("lazy.core.plugin").values(plugin, "opts", false))
      end
    end,
  })
end

-- lazy.nvim rebuilds 'runtimepath' from the folders that exist, so on a first start the folder
-- nvim-treesitter installs parsers and queries into (stdpath("data")/site) is left out of it for
-- the session. Put it back where Neovim has it, after the config folder.
local function site_on_rtp()
  local site = vim.fs.joinpath(vim.fn.stdpath("data"), "site")
  local rtp = vim.opt.rtp:get()
  if vim.list_contains(rtp, site) then
    return
  end
  vim.fn.mkdir(site, "p")
  local at = 1
  for i, dir in ipairs(rtp) do
    if dir == vim.fn.stdpath("config") then
      at = i + 1
      break
    end
  end
  table.insert(rtp, at, site)
  vim.opt.rtp = rtp
end

function M.setup(opts)
  site_on_rtp()
  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("nimblevim.syntax", { clear = true }),
    callback = function(ev)
      M.attach(ev.buf)
    end,
  })
  attach_all()
  M.install(opts.ensure_installed)
  on_spec_change(function(new)
    M.install(new.ensure_installed)
  end)
end

-- TSUpdate as a lazy.nvim build step, skipped with a message when the tree-sitter command is missing.
function M.update()
  if #require("nvim-treesitter").get_installed("parsers") == 0 then
    return
  elseif M.cli() then
    vim.cmd("TSUpdate")
  else
    warn(NO_CLI .. " Run :TSUpdate once tree-sitter-cli is installed.")
  end
end

-- Grow / shrink selection. Ranges are { start row, start col, end row, end col }, 0-based, end
-- exclusive, with a range that ends at column 0 of a line moved to the end of the line before.

local stack = { buf = -1 }

local function line(row)
  return vim.api.nvim_buf_get_lines(0, row, row + 1, false)[1] or ""
end

local function norm(sr, sc, er, ec)
  if ec == 0 and er > sr then
    er = er - 1
    ec = #line(er)
  end
  return { sr, sc, er, ec }
end

local function same(a, b)
  return a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

local function contains(a, b)
  return (a[1] < b[1] or a[1] == b[1] and a[2] <= b[2]) and (a[3] > b[3] or a[3] == b[3] and a[4] >= b[4])
end

local function selection()
  local v = vim.fn.getpos("v")
  local c = vim.api.nvim_win_get_cursor(0)
  local s, e = { v[2] - 1, v[3] - 1 }, { c[1] - 1, c[2] }
  if e[1] < s[1] or e[1] == s[1] and e[2] < s[2] then
    s, e = e, s
  end
  if vim.api.nvim_get_mode().mode == "V" then
    return { s[1], 0, e[1], #line(e[1]) }
  end
  local text = line(e[1])
  local ec = math.min(e[2], #text)
  if ec < #text then
    ec = ec + 1 + vim.str_utf_end(text, ec + 1)
  end
  return { s[1], s[2], e[1], ec }
end

local function select(r)
  if vim.api.nvim_get_mode().mode ~= "v" then
    vim.cmd("normal! v")
  end
  vim.api.nvim_win_set_cursor(0, { r[1] + 1, r[2] })
  vim.cmd("normal! o")
  vim.api.nvim_win_set_cursor(0, { r[3] + 1, math.max(r[4] - 1, 0) })
end

-- The smallest named node strictly around range, looking through injected languages to the outer ones.
local function around(range)
  local parser = vim.treesitter.get_parser(0, nil, { error = false })
  if not parser then
    return
  end
  parser:parse(true)
  local tree = parser:language_for_range(range)
  while tree do
    local node = tree:named_node_for_range(range, { ignore_injections = true })
    while node do
      local r = norm(node:range())
      if contains(r, range) and not same(r, range) then
        return r
      end
      node = node:parent()
    end
    tree = tree:parent()
  end
end

-- While selecting: select the node around the selection, then its parent on each press.
function M.grow()
  local buf = vim.api.nvim_get_current_buf()
  local cur = selection()
  if stack.buf ~= buf or not same(stack[#stack], cur) then
    stack = { buf = buf }
  end
  if not vim.treesitter.get_parser(buf, nil, { error = false }) then
    return vim.cmd("normal! v")
  end
  local r = around(cur)
  if r then
    select(r)
    stack[#stack + 1] = selection()
  end
end

-- While selecting: back to the node selected before the last grow.
function M.shrink()
  local buf = vim.api.nvim_get_current_buf()
  if stack.buf ~= buf or not same(stack[#stack], selection()) then
    stack = { buf = -1 }
    return vim.cmd("normal! V")
  end
  if #stack > 1 then
    stack[#stack] = nil
    select(stack[#stack])
  end
end

return M
