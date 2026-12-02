-- trouble.nvim v3. The list sits at the bottom, 12 rows high, grouped by file, with a preview of
-- the item under the cursor, and the old list keys j k Tab Ctrl-x m on top of v3's own. It wears
-- the panel look of ui/plugin_list.lua: a title row with its icon and the counts, file rows with
-- their type icon and folder, a severity icon and word and the message on item rows, line:col and
-- counts at the right edge, and a blank row between files.
local KEYROW = {
  { "<CR>", "jump" },
  { "<C-x>", "jump in a split" },
  { "m", "this file or all files" },
  { "P", "preview" },
  { "q", "close" },
  { "?", "all keys", right = true },
}

local SEVERITY = { "error", "warning", "info", "hint" }
local SEVERITY_HL = { "DiagnosticError", "DiagnosticWarn", "DiagnosticInfo", "DiagnosticHint" }
local COUNT = { { "error", "errors" }, { "warning", "warnings" }, { "info", "info" }, { "hint", "hints" } }
-- The severity word's column, after the 2-cell indent and the severity icon.
local SEVERITY_WIDTH = 10
local FILE_FILTER = "nimble.file"

local icons = require("nimblevim.ui.icons")

local function severity_icon(severity)
  return icons.chunk(icons.diagnostic(SEVERITY[severity] and severity or 1))
end

-- The byte where an item's message starts.
local function message_col(item)
  return 2 + #severity_icon(item.severity)[1] + SEVERITY_WIDTH
end

local current_ns = vim.api.nvim_create_namespace("nimblevim.diagnostics-list.current")
local group -- made at setup

local function nothing() end

local formatters = {
  nv_severity = function(ctx)
    local name = SEVERITY[ctx.item.severity] or SEVERITY[1]
    local hl = SEVERITY_HL[ctx.item.severity] or SEVERITY_HL[1]
    local icon = severity_icon(ctx.item.severity)
    return { { text = icon[1], hl = icon[2] }, { text = name .. (" "):rep(SEVERITY_WIDTH - #name), hl = hl } }
  end,
  nv_file = function(ctx)
    local file = ctx.item.filename or ""
    local dir = vim.fn.fnamemodify(file, ":~:.:h")
    local icon = icons.chunk(icons.file(file))
    local out = {
      { text = icon[1], hl = icon[2] },
      { text = vim.fn.fnamemodify(file, ":t"), hl = "NimbleListTitle" },
    }
    if dir ~= "." and dir ~= "" then
      out[3] = { text = "  " .. dir, hl = "NimbleListMeta" }
    end
    return out
  end,
  file_icon = nothing,
  kind_icon = nothing,
  directory_icon = nothing,
}

local function view_of(buf)
  for _, open in ipairs(require("trouble.view").get({ open = true })) do
    if open.view.win and open.view.win.buf == buf then
      return open.view
    end
  end
end

local function meta(view)
  local items = {}
  for _, section in ipairs(view.sections or {}) do
    if section.node then
      section.node:flatten(items)
    end
  end
  local counts = { 0, 0, 0, 0 }
  for _, item in ipairs(items) do
    local severity = SEVERITY[item.severity] and item.severity or 1
    counts[severity] = counts[severity] + 1
  end
  local out = {}
  for severity, n in ipairs(counts) do
    if n > 0 then
      out[#out + 1] = { ("%d %s"):format(n, COUNT[severity][n == 1 and 1 or 2]), SEVERITY_HL[severity] }
      out[#out + 1] = { "  " }
    end
  end
  out[#out + 1] = { view:get_filter(FILE_FILTER) and "this file" or "all files" }
  return out
end

-- The title in the window bar, the count of each file and the line:col of each item at the right
-- edge, and a blank row between files.
local function decorate(d, view)
  if d.win then
    local title = { icons.chunk("diagnostic.diagnostics"), { "Diagnostics", "NimbleListTitle" } }
    vim.wo[d.win].winbar = require("nimblevim.ui.plugin_list").winbar(title, meta(view))
  end
  local rows = view.renderer._locations
  for row, loc in pairs(rows) do
    if loc.first_line and loc.node then
      if loc.node.group then
        d:right(row - 1, tostring(loc.node:count()))
        if rows[row - 1] then
          d:gap(row - 2)
        end
      elseif loc.item and loc.item.pos then
        d:right(row - 1, ("%d:%d"):format(loc.item.pos[1], loc.item.pos[2] + 1))
      end
    end
  end
end

-- The message on the selected row in the bright text colour, as drawn.
local function mark_current(buf, win, view)
  vim.api.nvim_buf_clear_namespace(buf, current_ns, 0, -1)
  if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_buf(win) ~= buf then
    return
  end
  local row = vim.api.nvim_win_get_cursor(win)[1]
  local loc = view.renderer._locations[row]
  local line = vim.api.nvim_buf_get_lines(buf, row - 1, row, false)[1] or ""
  if loc and loc.item and loc.first_line and #line > message_col(loc.item) then
    vim.api.nvim_buf_set_extmark(buf, current_ns, row - 1, message_col(loc.item), {
      end_col = #line,
      hl_group = "TroubleNimbleSelected",
      priority = 4096,
    })
  end
end

local function diagnostics(buf)
  local view = view_of(buf)
  return view and view.opts.mode == "diagnostics" and view or nil
end

local function dress(args)
  vim.schedule(function()
    local buf = args.buf
    local win = vim.fn.bufwinid(buf)
    if win == -1 or vim.api.nvim_win_get_config(win).relative ~= "" then
      return
    end
    local list = require("nimblevim.ui.plugin_list")
    list.window(win)
    -- The selected row keeps the weight of its text: the drawn list is not bold.
    vim.wo[win].winhighlight = vim.wo[win].winhighlight:gsub("CursorLine:NimbleSelectLine", "CursorLine:Visual")
    list.attach(buf, function(d)
      local view = diagnostics(buf)
      if view then
        decorate(d, view)
        if d.win then
          mark_current(buf, d.win, view)
        end
      end
    end)
    vim.api.nvim_clear_autocmds({ group = group, buffer = buf, event = "CursorMoved" })
    vim.api.nvim_create_autocmd("CursorMoved", {
      group = group,
      buffer = buf,
      callback = function()
        local view = diagnostics(buf)
        if view then
          mark_current(buf, vim.api.nvim_get_current_win(), view)
        end
      end,
    })
  end)
end

-- trouble previews the item under the list cursor in a float over the file's window, centred
-- (zz). An item the file already shows keeps the file where it is, under its empty row, as drawn.
local function steady_preview()
  local preview = require("trouble.view.preview")
  local open = preview.open
  preview.open = function(view, item, o)
    local ret = open(view, item, o)
    pcall(function()
      local main, shown = view:main(), preview.preview
      local win = shown and shown.win
      if not (main and win and vim.api.nvim_win_is_valid(win) and item.pos) then
        return
      end
      if vim.api.nvim_win_get_buf(win) ~= vim.api.nvim_win_get_buf(main.win) then
        return
      end
      local before = vim.api.nvim_win_call(main.win, vim.fn.winsaveview)
      local lnum = item.pos[1]
      if lnum < before.topline or lnum > vim.fn.line("w$", main.win) then
        return
      end
      local cfg = vim.api.nvim_win_get_config(win)
      if before.topfill > 0 and cfg.row == 0 then
        local place = { relative = cfg.relative, win = cfg.win, row = 1, col = cfg.col, height = cfg.height - 1 }
        vim.api.nvim_win_set_config(win, place)
      end
      vim.api.nvim_win_call(win, function()
        vim.fn.winrestview({ topline = before.topline, topfill = 0, lnum = lnum, col = item.pos[2] })
      end)
      -- The file's indent guide (ui.indent) shows in the float too.
      local guide = vim.api.nvim_create_namespace("MiniIndentscope")
      local scoped = vim.api.nvim__ns_get(guide).wins or {}
      if vim.tbl_contains(scoped, main.win) and not vim.tbl_contains(scoped, win) then
        vim.api.nvim__ns_set(guide, { wins = vim.list_extend({ win }, scoped) })
      end
    end)
    return ret
  end
end

local function setup(_, opts)
  require("trouble").setup(opts)
  steady_preview()
  group = vim.api.nvim_create_augroup("nimblevim.diagnostics-list", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "trouble",
    desc = "The panel look on the diagnostics list",
    callback = dress,
  })
  require("nimblevim.ui.sidebar").watch(
    "diagnostics",
    { filetype = "trouble", title = "Diagnostics", keys = KEYROW, hide_cursor = true }
  )
end

return {
  id = "tools.diagnostics-list",
  name = "Diagnostics list",
  group = "Tools",
  default = false,
  plugins = function()
    return {
      {
        "folke/trouble.nvim",
        cmd = "Trouble",
        config = setup,
        opts = {
          -- The window bar holds the title and the blank first line is the row under it.
          win = { position = "bottom", size = 12, padding = { top = 1, left = 0 } },
          icons = {
            indent = { top = "", middle = "", last = "", fold_open = "", fold_closed = "", ws = "  " },
            folder_closed = "",
            folder_open = "",
          },
          formatters = formatters,
          keys = {
            j = "next",
            k = "prev",
            ["<tab>"] = "jump",
            ["<c-x>"] = "jump_split",
            m = {
              action = function(view)
                -- The filter's header line is blank and takes the place of the top padding.
                local on = view:get_filter(FILE_FILTER) == nil
                view.opts.win.padding = vim.tbl_extend("force", view.opts.win.padding or {}, { top = on and 0 or 1 })
                view:filter({ buf = 0 }, { id = FILE_FILTER, template = "", del = not on })
              end,
              desc = "This file or all files",
            },
          },
          modes = {
            lsp_definitions = { auto_jump = true },
            -- Set after the merge with the source's defaults, which would keep their directory group.
            diagnostics = {
              config = function(o)
                o.groups = { { "filename", format = "{nv_file}" } }
                o.format = "{nv_severity}{message}"
              end,
            },
          },
        },
      },
    }
  end,
}
