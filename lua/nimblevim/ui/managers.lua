-- The plugin manager (lazy.nvim) and tool installer (Mason) windows in the frame's look: the frame's
-- border on the window's fill, the fading backdrop, the drawn sizes, the kit's icons (ui/icons.lua)
-- for marks, load reasons, headings and languages, and the selected row with its bar (ui/mark.lua).
local M = {}

local frame = require("nimblevim.ui.frame")
local icons = require("nimblevim.ui.icons")

-- Sizes inside the border on a 150x42 screen, as fractions both plugins scale by. The half cell
-- makes their floor() land on the drawn size.
local function fraction(n, whole)
  return (n + 0.5) / whole
end

local function glyph(name)
  return icons.get(name).glyph
end

-- lazy.nvim's load reasons with an icon: its role, whether the word stays after it ("event
-- VimEnter"; start shows its value alone) and, for a plugin, the package icon in the reason's blue.
M.reasons = {
  cmd = { role = "reason.command", word = true },
  event = { role = "reason.event", word = true },
  ft = { role = "reason.filetype", word = true },
  plugin = { role = "ui.plugin", word = true, hl = "NimbleIconBlue" },
  require = { role = "reason.require", word = true },
  source = { role = "reason.source", word = true },
  start = { role = "reason.start" },
}

-- A reason as lazy.nvim shows it, "<icon> event VimEnter". The leading space puts two spaces
-- between a plugin's time and its reasons, and between reasons.
local function reason(key)
  local r = M.reasons[key]
  return " " .. glyph(r.role) .. (r.word and " " .. key or "")
end

-- lazy.nvim's `ui`. Reasons without an icon in the kit keep their word ("keys <leader>f").
M.lazy = {
  size = { width = fraction(138, 150), height = fraction(32, 42) },
  border = frame.border,
  backdrop = frame.blend,
  pills = true,
  title = {
    { "─", "NimbleFrameBorder" },
    { " " },
    { glyph("ui.plugin") .. " ", { "NimbleFrameBorder", "NimbleIconMuted" } },
    { "lazy.nvim " },
  },
  title_pos = "left",
  icons = {
    cmd = reason("cmd"),
    config = "",
    debug = "",
    event = reason("event"),
    favorite = "",
    ft = reason("ft"),
    init = " init",
    import = " import",
    keys = " keys",
    lazy = "",
    loaded = glyph("mark.present"),
    not_loaded = glyph("mark.absent"),
    plugin = reason("plugin"),
    runtime = " runtime",
    require = reason("require"),
    source = reason("source"),
    start = reason("start"),
    task = "",
    list = { "-", "-", "-", "-" },
  },
}

-- Mason's `ui` (modules/editor/lsp.lua).
M.mason = {
  border = frame.border,
  backdrop = frame.blend,
  width = fraction(84, 150),
  height = fraction(31, 42),
  icons = {
    package_installed = glyph("mark.present"),
    package_pending = glyph("mark.pending"),
    package_uninstalled = glyph("mark.absent"),
  },
}

-- Groups each window takes in place of the global ones: lazy.nvim draws plugin load times in
-- Bold; Mason its "Language Filter:" in Bold and its notes in Comment (italic under Nimble).
local MAP = {
  lazy = { "Bold:LazyComment" },
  mason = { "Bold:MasonHeading", "Comment:MasonMuted", "WinBar:MasonNormal", "WinBarNC:MasonNormal" },
}

-- A plugin row of lazy.nvim, "    <mark> name": the byte where the name starts and whether the
-- plugin is loaded; nil for any other line.
function M.lazy_plugin(line)
  for _, key in ipairs({ "loaded", "not_loaded" }) do
    local lead = "    " .. M.lazy.icons[key] .. " "
    if vim.startswith(line, lead) and line:find("^%S", #lead + 1) then
      return #lead, key == "loaded"
    end
  end
end

-- lazy.nvim's buffer starts with a blank line; the drawing has the buttons right under the border.
-- The view starts on line 2 (with no 'scrolloff' to pull it back), and the cursor, which lazy.nvim
-- leaves on line 1, goes to the first plugin when the window opens, else to line 2.
local function lazy_top(win)
  if not vim.api.nvim_win_is_valid(win) then
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  if vim.api.nvim_win_get_cursor(win)[1] == 1 then
    local row = vim.b[buf].nimble_lazy_shown and 2 or nil
    if not row then
      for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
        if M.lazy_plugin(line) then
          row = i
          vim.b[buf].nimble_lazy_shown = true
          break
        end
      end
    end
    if not row or row > vim.api.nvim_buf_line_count(buf) then
      return
    end
    vim.api.nvim_win_set_cursor(win, { row, 0 })
  end
  if vim.fn.line("w0", win) == 1 then
    vim.api.nvim_win_call(win, function()
      vim.fn.winrestview({ topline = 2 })
    end)
  end
end

-- Inline icons go in as extmarks of their own, placed again after every change of the plugin's
-- buffer (an ephemeral inline mark does not show).
local placed = vim.api.nvim_create_namespace("nimblevim.managers.marks")

-- Marks a list of { row, col, opts } in the placed namespace.
local function place(buf, marks)
  vim.api.nvim_buf_clear_namespace(buf, placed, 0, -1)
  for _, m in ipairs(marks) do
    pcall(vim.api.nvim_buf_set_extmark, buf, placed, m[1], m[2], m[3])
  end
end

local function inline(chunks)
  return { virt_text = chunks, virt_text_pos = "inline" }
end

-- A section heading in lazy.nvim, "  Not Loaded (9)", gets its icon before the title and a second
-- space before the count, as drawn.
function M.lazy_marks(buf)
  local marks = {}
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local title = line:match("^  (%u[^(]-) %(%d+%)$")
    local role = title and icons.heading(title)
    if role then
      marks[#marks + 1] = { i - 1, 2, inline({ icons.chunk(role) }) }
      marks[#marks + 1] = { i - 1, 2 + #title, inline({ { " " } }) }
    end
  end
  return marks
end

-- Runs fn(buf) after each change of buf's lines, once per batch of changes, while win shows it.
local function after_changes(buf, win, fn)
  local pending = false
  vim.api.nvim_buf_attach(buf, false, {
    on_lines = function()
      if not vim.api.nvim_win_is_valid(win) then
        return true
      end
      if not pending then
        pending = true
        vim.schedule(function()
          pending = false
          if vim.api.nvim_buf_is_valid(buf) then
            fn(buf)
          end
        end)
      end
    end,
  })
  fn(buf)
end

local function follow_lazy(win)
  local buf = vim.api.nvim_win_get_buf(win)
  if vim.b[buf].nimble_lazy_top == win then
    return
  end
  vim.b[buf].nimble_lazy_top = win
  vim.wo[win].scrolloff = 0
  after_changes(buf, win, function()
    lazy_top(win)
    place(buf, M.lazy_marks(buf))
  end)
  vim.api.nvim_create_autocmd("CursorMoved", {
    buffer = buf,
    callback = function()
      vim.schedule(function()
        lazy_top(win)
      end)
    end,
  })
end

-- The border on the window's fill and the selected row, once the plugin has set up its window.
function M.window(win)
  if not (win and vim.api.nvim_win_is_valid(win)) or vim.api.nvim_win_get_config(win).relative == "" then
    return
  end
  local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
  local hl = vim.wo[win].winhighlight
  for _, item in ipairs(vim.list_extend({ "FloatBorder:NimbleFrameBorder" }, MAP[ft] or {})) do
    if not hl:find(item:match("^[^:]+:"), 1, true) then
      hl = (hl == "" and "" or hl .. ",") .. item
    end
  end
  vim.wo[win].winhighlight = hl
  if vim.wo[win].conceallevel == 0 then
    vim.wo[win].conceallevel = 2
  end
  vim.wo[win].concealcursor = "n"
  if ft == "lazy" then
    follow_lazy(win)
  end
  -- Mason's selected name is bright and bold; lazy.nvim's row keeps its colours and weights, its
  -- name is lit by the provider below.
  require("nimblevim.ui.mark").window(win, { line = ft == "mason" and "NimbleSelect" or "Visual" })
end

local REASON_KEY = {}
for key in pairs(M.reasons) do
  REASON_KEY["LazyReason" .. key:sub(1, 1):upper() .. key:sub(2)] = key
end

-- lazy.nvim colours as drawn: the loaded and not loaded marks, each reason's icon in its colour and
-- its word muted ("event" in "event VimEnter"), the key alone lit and bold in a button ("(I)"), the
-- names of plugins not loaded muted, and the selected name bright and bold. Returns
-- { { from, to, group } } for row (0-based) of the window's buffer.
function M.lazy_colours(win, row)
  local buf = vim.api.nvim_win_get_buf(win)
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
  local out = {}
  local function paint(from, to, hl)
    out[#out + 1] = { from, to, hl }
  end
  local ok, config = pcall(require, "lazy.core.config")
  if not ok then
    return out
  end
  local marks = vim.api.nvim_buf_get_extmarks(buf, config.ns, { row, 0 }, { row, -1 }, { details = true })
  local buttons = {}
  for _, m in ipairs(marks) do
    if m[4].hl_group == "LazyButton" then
      buttons[#buttons + 1] = { m[3], m[4].end_col }
    end
  end
  for _, m in ipairs(marks) do
    local hl, from, to = m[4].hl_group, m[3], m[4].end_col
    local text = to and line:sub(from + 1, to) or ""
    local r = M.reasons[REASON_KEY[hl] or ""]
    local icon = r and " " .. glyph(r.role)
    if icon and vim.startswith(text, icon) then
      paint(from + 1, from + #icon, r.hl or icons.get(r.role).hl)
      if text:sub(#icon + 1):find("^ %l+ $") then
        paint(from + #icon + 1, to, "LazyComment")
      end
    elseif type(hl) == "string" and hl:find("^LazyReason") and text:find("^ ?%l+ $") then
      paint(from, to, "LazyComment")
    elseif hl == "LazySpecial" and text:find("^%(.%)$") then
      for _, b in ipairs(buttons) do
        if from >= b[1] and to <= b[2] then
          paint(from, from + 1, "NimbleLazyButton")
          paint(from + 1, to - 1, "NimbleKey")
          paint(to - 1, to, "NimbleLazyButton")
        end
      end
    end
  end
  local name, loaded = M.lazy_plugin(line)
  if not name then
    return out
  end
  paint(4, name - 1, icons.get(loaded and "mark.present" or "mark.absent").hl)
  local to = (line:find(" ", name + 1, true) or #line + 1) - 1
  if vim.api.nvim_win_get_cursor(win)[1] == row + 1 then
    paint(name, to, "NimbleSelect")
  elseif not loaded then
    paint(name, to, "LazyComment")
  end
  return out
end

local hl_ns = vim.api.nvim_create_namespace("nimblevim.managers.lazy")
vim.api.nvim_set_decoration_provider(hl_ns, {
  on_win = function(_, _, buf)
    return vim.bo[buf].filetype == "lazy"
  end,
  on_line = function(_, win, buf, row)
    local ok, colours = pcall(M.lazy_colours, win, row)
    for _, c in ipairs(ok and colours or {}) do
      local opts = { end_col = c[2], hl_group = c[3], priority = 4200, ephemeral = true }
      pcall(vim.api.nvim_buf_set_extmark, buf, hl_ns, row, c[1], opts)
    end
  end,
})

-- Mason's package languages (its registry's `languages`) by the file type whose icon they show.
local LANGUAGES = {
  bash = "shell",
  blade = "blade",
  css = "css",
  dart = "dart",
  docker = "docker",
  emmet = "html",
  html = "html",
  javascript = "js",
  json = "json",
  less = "css",
  lua = "lua",
  luau = "lua",
  markdown = "markdown",
  mksh = "shell",
  php = "php",
  python = "python",
  rust = "rust",
  scss = "css",
  shell = "shell",
  sql = "sql",
  toml = "toml",
  typescript = "ts",
  vue = "vue",
  yaml = "yaml",
  zsh = "shell",
}

local language_of = {}

-- The file-type icon of a Mason package: the one file type all its languages share, TypeScript
-- for a server of JavaScript and TypeScript; nil for a tool of many languages, or of none.
function M.language(name)
  if language_of[name] == nil then
    local ok, pkg = pcall(function()
      return require("mason-registry").get_package(name)
    end)
    if not ok then
      return nil
    end
    local types = {}
    for _, language in ipairs(pkg.spec.languages or {}) do
      types[LANGUAGES[language:lower()] or "?"] = true
    end
    if types.js and types.ts then
      types.js = nil
    end
    local list = vim.tbl_keys(types)
    language_of[name] = #list == 1 and list[1] ~= "?" and icons.get("file." .. list[1]) or false
  end
  return language_of[name] or nil
end

local MASON_MARKS = {
  { "package_installed", "mark.present" },
  { "package_pending", "mark.pending" },
  { "package_uninstalled", "mark.absent" },
}

local function groups_at(buf, row)
  local out = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, -1, { row, 0 }, { row, -1 }, { details = true })) do
    if m[4].hl_group then
      out[#out + 1] = { col = m[3], group = m[4].hl_group }
    end
  end
  return out
end

-- Mason as drawn: the tools icon in its header pill, re-centred; the filter icon; the icon of a
-- heading ("Installed") with a second space before its count; each package's mark in its colour and
-- its language icon (blank when it has none); and a blank row between the link and the tabs.
function M.mason_marks(buf)
  local marks = {}
  local function add(row, col, opts)
    marks[#marks + 1] = { row, col, opts }
  end
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local row = i - 1
    if row < 8 and line:find("https://github.com/mason-org/mason.nvim", 1, true) then
      add(row, 0, { virt_lines = { { { "" } } } })
    end
    local filter = line:find("Language Filter:", 1, true)
    local heading = line:match("^%s+(%u%a+)$")
    local role = heading and icons.heading(heading)
    if row < 3 and line:find("mason.nvim", 1, true) then
      for _, g in ipairs(groups_at(buf, row)) do
        if g.group == "MasonHeader" or g.group == "MasonHeaderSecondary" then
          -- The pill is bold and on the selection colour (theme/plugins.lua); its icon is not bold.
          local tools = icons.get("ui.tools")
          add(row, g.col + 1, inline({ { tools.glyph, { "Visual", tools.hl } }, { " ", g.group } }))
          if line:find("^ ") then
            add(row, 0, { end_col = 1, conceal = "" })
          end
          break
        end
      end
    elseif filter then
      add(row, filter - 1, inline({ icons.chunk("ui.filter") }))
    elseif role then
      local col = #line - #heading
      add(row, col, inline({ icons.chunk(role) }))
      add(row, #line, inline({ { " " } }))
    else
      for _, m in ipairs(MASON_MARKS) do
        local lead, name = line:match("^(%s+" .. vim.pesc(M.mason.icons[m[1]]) .. " )(%S+)")
        if lead then
          -- Mason draws its mark bold: it is hidden, and the kit's shows after it.
          local icon = icons.get(m[2])
          add(row, #lead - #icon.glyph - 1, { end_col = #lead - 1, conceal = "" })
          add(row, #lead - 1, inline({ { icon.glyph, icon.hl } }))
          local language = M.language(name)
          add(row, #lead, inline({ language and icons.chunk(language) or { "  " } }))
          break
        end
      end
    end
  end
  return marks
end

local function follow_mason(buf, win)
  if vim.b[buf].nimble_mason == win then
    return
  end
  vim.b[buf].nimble_mason = win
  after_changes(buf, win, function()
    place(buf, M.mason_marks(buf))
  end)
end

function M.setup()
  -- lazy.nvim reads its ui options each time a window opens; its first install window, opened
  -- before Nimble Vim loads, keeps lazy.nvim's own.
  local ok, config = pcall(require, "lazy.core.config")
  if ok and config.options and config.options.ui then
    config.options.ui = vim.tbl_deep_extend("force", config.options.ui, M.lazy)
  end
  local group = vim.api.nvim_create_augroup("nimblevim.managers", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = { "lazy", "mason" },
    callback = function(ev)
      vim.schedule(function()
        local win = vim.fn.bufwinid(ev.buf)
        M.window(win)
        if ev.match == "mason" and win ~= -1 then
          follow_mason(ev.buf, win)
        end
      end)
    end,
  })
  -- lazy.nvim sets its window highlights again after a resize.
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "LazyFloatResized",
    callback = function()
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "lazy" then
          M.window(win)
        end
      end
    end,
  })
end

return M
