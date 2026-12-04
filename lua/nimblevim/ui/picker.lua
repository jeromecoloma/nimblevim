-- Telescope pickers in the shared frame (ui/frame.lua), through Telescope's create_layout. The
-- frame holds the header (title, "N of M"), the field and the rule with its key row; the prompt,
-- the result list and the preview are windows laid over it.
--
--   side      list on the left, preview on the right (Find files and most pickers)
--   stacked   list over the preview (Search text in files)
--
-- A picker without a previewer takes the side shape with the list alone, in a narrower frame.
local M = {}

local frame = require("nimblevim.ui.frame")
local icons = require("nimblevim.ui.icons")

local ns = vim.api.nvim_create_namespace("nimblevim.picker")
local sel_ns = vim.api.nvim_create_namespace("nimblevim.picker.selection")
M.ns, M.sel_ns = ns, sel_ns

-- The drawn sizes on a 150x42 screen, scaled to the screen they open on.
M.screen = { columns = 150, lines = 42 }
M.sizes = {
  side = { width = 126, height = 30, list = 55 },
  stacked = { width = 122, height = 34, results = 6 },
  plain = { width = 82, height = 32 },
}
-- Below this inner width the side shape drops its preview.
M.min_side = 90

M.keys = {
  { "<CR>", "open" },
  { "<C-v>", "split" },
  { "<Esc>", "close", right = true },
}

-- On the selected row, the parts a picker colours itself take these instead (bright, plain).
local SELECTED = {
  side = { TelescopeResultsComment = "NimbleFinderSelPath" },
  stacked = {
    TelescopeResultsComment = "NimbleFinderSelText",
    TelescopeResultsLineNr = "NimbleFinderSelNumber",
  },
}

local function scale(n, drawn, now)
  return math.floor(n * now / drawn + 0.5)
end

local function valid_win(win)
  return win and vim.api.nvim_win_is_valid(win)
end

local function valid_buf(buf)
  return buf and vim.api.nvim_buf_is_valid(buf)
end

-- The frame's width, height and side for a shape, on screen ({ columns, lines }, default the
-- editor's).
function M.frame_size(shape, preview, screen)
  screen = screen or { columns = vim.o.columns, lines = vim.o.lines }
  local cols, lines = screen.columns, screen.lines
  local s = M.sizes[shape]
  if shape == "side" and not preview then
    s = M.sizes.plain
  end
  local width = scale(s.width, M.screen.columns, cols)
  local height = scale(s.height, M.screen.lines, lines)
  local side
  if shape == "side" and preview then
    local inner = math.min(width, cols - 2) - 2
    if inner >= M.min_side then
      -- The list pane, rule and key row end one cell before the preview; the frame keeps its two
      -- cells of padding inside that, so the count and the keys end three cells from the preview.
      local list = scale(s.list, M.sizes.side.width - 2, inner)
      side = inner - list + 1
    end
  end
  return width, height, side
end

local function rect(row, col, width, height)
  return { row = row, col = col, width = math.max(1, width), height = math.max(1, height) }
end

-- Where each window goes, from the frame's layout: state = { frame = { layout }, shape,
-- want_preview }.
function M.places(state)
  local l = state.frame.layout
  local inner = l.inner
  local out = { prompt = rect(l.field.row, l.field.col, l.field.width, 1) }
  if state.shape == "stacked" then
    local rows = math.min(M.sizes.stacked.results, l.body.height)
    out.results = rect(l.body.row, inner.col, inner.width, rows)
    local block = l.body.height - rows - 1
    if state.want_preview and block >= 6 then
      -- A blank row, then a rule (the frame's), then the path, a blank row and the preview.
      out.rule = l.body.row + rows + 1
      out.block = rect(out.rule + 1, inner.col, inner.width, block - 1)
      out.preview = rect(out.block.row + 2, inner.col, inner.width, block - 4)
      out.path = { line = 0, pad = l.pad }
    else
      out.results.height = l.body.height
    end
  elseif l.side then
    -- The list ends at the frame's divider; the preview's block starts after it.
    out.results = rect(l.body.row, inner.col, l.divider - inner.col, l.body.height)
    out.block = rect(inner.row, l.side.col, l.side.width, inner.height)
    out.preview = rect(inner.row + 2, out.block.col + l.pad, out.block.width - 2 * l.pad, inner.height - 2)
    out.path = { line = 0, pad = l.pad }
  else
    out.results = rect(l.body.row, inner.col, inner.width, l.body.height)
  end
  return out
end

local function config(r, zindex)
  return {
    relative = "editor",
    row = r.row,
    col = r.col,
    width = r.width,
    height = r.height,
    zindex = zindex,
    border = "none",
    focusable = true,
  }
end

local PREVIEW = {
  number = false,
  relativenumber = false,
  cursorline = false,
  signcolumn = "no",
  foldcolumn = "0",
  foldenable = false,
  statuscolumn = "",
  list = false,
  spell = false,
  wrap = false,
  colorcolumn = "",
  winbar = "",
  scrolloff = 0,
  sidescrolloff = 0,
  fillchars = "eob: ",
}

-- The preview is not a minimal window: a minimal float resets its options whenever Telescope shows
-- another file in it.
local function preview_options(win, shape)
  for k, v in pairs(PREVIEW) do
    vim.wo[win][k] = v
  end
  if shape == "stacked" then
    vim.wo[win].number = true
    vim.wo[win].numberwidth = 1
    vim.wo[win].cursorline = true
    -- The frame's padding, then the number in 4 cells and 3 blank: the code starts as drawn,
    -- and the current line's band still runs from the border.
    vim.wo[win].statuscolumn = "  %4{v:virtnum == 0 ? v:lnum : ''}   "
    vim.w[win].nimble_match_third = true
  end
  vim.wo[win].winhighlight = "Normal:TelescopePreviewNormal"
end

-- The stacked preview shows the match a third of the way down (the sixth of fifteen rows, as
-- drawn), where Telescope centres it.
function M.place_match(win)
  if not (valid_win(win) and vim.w[win].nimble_match_third) then
    return
  end
  local row = vim.api.nvim_win_get_cursor(win)[1]
  local above = math.floor(vim.api.nvim_win_get_height(win) / 3)
  vim.api.nvim_win_call(win, function()
    vim.fn.winrestview({ topline = math.max(1, row - above) })
  end)
end

-- Telescope's buffer_previewer_maker, with the match placed after Telescope has moved to it.
function M.previewer_maker(path, bufnr, opts)
  local done = opts.callback
  if done and opts.winid then
    opts.callback = function(buf)
      done(buf)
      M.place_match(opts.winid)
    end
  end
  require("telescope.previewers").buffer_previewer_maker(path, bufnr, opts)
end

-- The stacked shape's rule between the list and the preview, joined to the border.
local function patch_rule(state)
  local f = state.frame
  local rule = state.places and state.places.rule
  if f:valid() and not vim.deep_equal(f.rules or {}, { rule }) then
    f:set_rules({ rule })
  end
end

local function move(win, r, zindex)
  if valid_win(win) and r then
    vim.api.nvim_win_set_config(win, config(r, zindex))
  end
end

local function place(state)
  local p = M.places(state)
  state.places = p
  local z = state.zindex
  move(state.prompt, p.prompt, z + 2)
  move(state.results, p.results, z + 1)
  move(state.block, p.block, z + 1)
  move(state.preview, p.preview, z + 2)
  patch_rule(state)
  M.show_path(state)
end

-- "<folder> app › Services › <icon> CartService.php" on the preview's top row, dimmed but for the
-- name; nothing without a selection.
function M.show_path(state)
  local buf = state.block_buf
  local p = state.places and state.places.path
  if not (valid_buf(buf) and p) then
    return
  end
  local entry = state.picker and state.picker._selection_entry
  local path = entry and require("telescope.from_entry").path(entry, false, false)
  local lines = {}
  for i = 1, p.line + 1 do
    lines[i] = ""
  end
  local hls = {}
  if path and path ~= "" then
    path = vim.fn.fnamemodify(path, ":~:.")
    local parts = vim.split(path, "/", { plain = true, trimempty = true })
    local text = string.rep(" ", p.pad)
    local function icon(role)
      hls[#hls + 1] = { #text, #text + #role.glyph, role.hl }
      text = text .. role.glyph .. " "
    end
    for i, part in ipairs(parts) do
      if i == 1 and #parts > 1 then
        icon(icons.folder())
      end
      if i < #parts then
        hls[#hls + 1] = { #text, #text + #part + #" › " }
        text = text .. part .. " › "
      else
        icon(icons.file(part))
        text = text .. part
      end
    end
    lines[p.line + 1] = text
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, h in ipairs(hls) do
    vim.api.nvim_buf_set_extmark(buf, ns, p.line, h[1], { end_col = h[2], hl_group = h[3] or "NimbleListMeta" })
  end
  if valid_win(state.preview) then
    local hide = path == nil or path == ""
    if vim.api.nvim_win_get_config(state.preview).hide ~= hide then
      vim.api.nvim_win_set_config(state.preview, { hide = hide })
    end
  end
end

-- The words searched for, as the result rows and the preview mark them (stacked shape).
local function mark_preview(state)
  local win = state.preview
  if not valid_win(win) or state.shape ~= "stacked" then
    return
  end
  if state.match then
    pcall(vim.fn.matchdelete, state.match, win)
    state.match = nil
  end
  local entry = state.picker._selection_entry
  local term = state.term and state.term(state.picker)
  if entry and entry.lnum and term and term ~= "" then
    local pattern = ("\\%%%dl\\c\\V%s"):format(entry.lnum, vim.fn.escape(term, "\\"))
    state.match = vim.fn.matchadd("TelescopePreviewMatch", pattern, 20, -1, { window = win })
  end
end

-- The selected row: bright and bold where the picker leaves the text plain, its own dim parts
-- brightened (SELECTED), the matches kept.
function M.paint(state)
  local picker = state.picker
  local buf = picker.results_bufnr
  if not valid_buf(buf) then
    return
  end
  vim.api.nvim_buf_clear_namespace(buf, sel_ns, 0, -1)
  local row, entry = picker._selection_row, picker._selection_entry
  if not (row and entry) then
    return
  end
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
  if not line or line == "" then
    return
  end
  local caret = picker.selection_caret or ""
  local first = vim.startswith(line, caret) and #caret or 0
  local spaces = vim.api.nvim_get_namespaces()
  local function marks(name)
    local id = spaces[name]
    return id and vim.api.nvim_buf_get_extmarks(buf, id, { row, 0 }, { row, -1 }, { details = true }) or {}
  end
  -- The file-type icon keeps its colour and weight: the selection starts after it.
  for _, m in ipairs(marks("telescope_entry")) do
    local d = m[4]
    if m[3] == first and d.hl_group and vim.startswith(d.hl_group, "NimbleIcon") and d.end_row == row then
      first = d.end_col
    end
  end
  vim.api.nvim_buf_set_extmark(buf, sel_ns, row, first, {
    end_col = #line,
    hl_group = "NimbleSelect",
    priority = 150,
  })
  local map = SELECTED[state.shape] or {}
  for _, m in ipairs(marks("telescope_entry")) do
    local d, to = m[4], nil
    to = d.hl_group and map[d.hl_group]
    if to and d.end_row == row then
      vim.api.nvim_buf_set_extmark(buf, sel_ns, row, m[3], { end_col = d.end_col, hl_group = to, priority = 4100 })
    end
  end
  for _, m in ipairs(marks("telescope_matching")) do
    local d = m[4]
    if d.end_row == row then
      vim.api.nvim_buf_set_extmark(buf, sel_ns, row, m[3], {
        end_col = d.end_col,
        hl_group = d.hl_group or "TelescopeMatching",
        priority = 4101,
      })
    end
  end
end

-- "<none> No matches" and a hint under the words, while a finished search with text in the field
-- found nothing.
function M.empty(state, on)
  local buf = state.picker.results_bufnr
  if not valid_buf(buf) then
    return
  end
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  if not on then
    return
  end
  local pad = string.rep(" ", frame.pad)
  local none = icons.chunk("mark.none")
  local mark = { virt_text = { { pad }, none, { "No matches", "NimbleKeyLabel" } }, virt_text_pos = "overlay" }
  if state.hint then
    -- Telescope may have cut the list to one empty line: the hint goes under it, under the words.
    local key = require("nimblevim.panel.ui").label(state.hint[1])
    local indent = pad .. string.rep(" ", vim.api.nvim_strwidth(none[1]))
    mark.virt_lines = { { { indent }, { key, "NimbleKey" }, { " " .. state.hint[2], "NimbleKeyLabel" } } }
  end
  vim.api.nvim_buf_set_extmark(buf, ns, 0, 0, mark)
end

-- Telescope's get_status_text: the count goes to the frame's header ("5 of 20"), the empty state
-- to the list, and nothing is drawn in the field.
function M.status(picker, opts)
  local total = picker.stats.processed or 0
  local shown = total - (picker.stats.filtered or 0)
  local state = picker.layout and picker.layout.nimble
  if not state then
    return total > 0 and ("%d / %d"):format(shown, total) or ""
  end
  local done = opts and opts.completed
  local typed = (picker:_get_prompt() or "") ~= ""
  local count = ""
  if total > 0 or (done and typed) then
    count = ("%d of %d"):format(shown, total)
  end
  -- Telescope also calls this while the prompt's text changes, when no buffer may change: draw on
  -- the next tick, the latest status only.
  state.status = { count = count, empty = done and typed and shown == 0 }
  if not state.drawing then
    state.drawing = true
    vim.schedule(function()
      state.drawing = false
      local s = state.status
      if not (s and state.frame:valid()) then
        return
      end
      if s.count ~= state.frame.opts.count then
        state.frame:set_count(s.count)
        patch_rule(state)
      end
      M.empty(state, s.empty)
    end)
  end
  return ""
end

local function scratch()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  return buf
end

-- A create_layout for Telescope. opts:
--   shape   "side" (default) or "stacked"
--   keys    the key row (default M.keys)
--   hint    { key, text } under "No matches"
--   term    function(picker) -> the text searched for, marked in the preview (stacked)
function M.create(opts)
  opts = opts or {}
  return function(picker)
    local Layout = require("telescope.pickers.layout")
    local state = {
      picker = picker,
      shape = opts.shape or "side",
      hint = opts.hint,
      term = opts.term,
      zindex = 50,
    }
    state.preview_on = picker.previewer ~= nil and picker.previewer ~= false

    local function sized(f)
      local width, height, side = M.frame_size(state.shape, state.preview_on)
      if f then
        local same = f.opts.width == width and f.opts.height == height and f.opts.side == side
        f.opts.width, f.opts.height, f.opts.side = width, height, side
        return same
      end
      return width, height, side
    end

    return Layout({
      picker = picker,
      mount = function(self)
        local width, height, side = sized()
        local f = frame.open({
          width = width,
          height = height,
          side = side,
          divider = true,
          title = picker.prompt_title,
          count = "",
          field = true,
          keys = opts.keys or M.keys,
          zindex = state.zindex,
          on_resize = function(f)
            if not sized(f) then
              return f:relayout()
            end
            place(state)
          end,
        })
        state.frame = f
        state.want_preview = state.preview_on and (state.shape == "stacked" or side ~= nil)
        local p = M.places(state)
        state.places = p
        local z = state.zindex

        local results_buf = scratch()
        local rwin = vim.api.nvim_open_win(
          results_buf,
          false,
          vim.tbl_extend("force", config(p.results, z + 1), { style = "minimal", noautocmd = true })
        )
        vim.wo[rwin].winhighlight = "Normal:NimbleFrame,NormalFloat:NimbleFrame"
        vim.wo[rwin].wrap = false
        state.results = rwin
        f:attach(rwin)
        self.results = Layout.Window({ bufnr = results_buf, winid = rwin })

        if p.block then
          local bbuf = scratch()
          local bwin = vim.api.nvim_open_win(
            bbuf,
            false,
            vim.tbl_extend("force", config(p.block, z + 1), { style = "minimal", focusable = false, noautocmd = true })
          )
          vim.wo[bwin].winhighlight = "Normal:TelescopePreviewNormal,NormalFloat:TelescopePreviewNormal"
          state.block, state.block_buf = bwin, bbuf
          f:attach(bwin)
        end
        if p.preview then
          local pbuf = scratch()
          local pwin = vim.api.nvim_open_win(pbuf, false, vim.tbl_extend("force", config(p.preview, z + 2), { noautocmd = true }))
          preview_options(pwin, state.shape)
          state.preview = pwin
          f:attach(pwin)
          self.preview = Layout.Window({ bufnr = pbuf, winid = pwin })
        end

        local prompt_buf = vim.api.nvim_create_buf(false, true)
        local qwin = vim.api.nvim_open_win(prompt_buf, true, vim.tbl_extend("force", config(p.prompt, z + 2), { style = "minimal" }))
        vim.wo[qwin].winhighlight = table.concat({
          "Normal:TelescopePromptNormal",
          "NormalFloat:TelescopePromptNormal",
          "TelescopePromptPrefix:" .. icons.get("ui.search").hl,
        }, ",")
        state.prompt = qwin
        f:attach(qwin)
        self.prompt = Layout.Window({ bufnr = prompt_buf, winid = qwin })

        patch_rule(state)
        M.show_path(state)
        self.nimble = state

        -- Selection changes go through set_selection: follow them with the row look, the path and
        -- the marks in the preview.
        local set_selection = picker.set_selection
        picker.set_selection = function(pk, row)
          set_selection(pk, row)
          if state.frame:valid() then
            M.paint(state)
            M.show_path(state)
            mark_preview(state)
          end
        end
      end,
      unmount = function(self)
        -- Insert mode ends here, before the prompt window closes. Left in Insert mode, the prompt
        -- buffer keeps it to give back, and its deletion waits: any plugin that looks at that buffer
        -- meanwhile (the first file opened loads several) brings Insert mode back in the file.
        if state.prompt == vim.api.nvim_get_current_win() and vim.fn.mode() == "i" then
          vim.cmd.stopinsert()
        end
        if state.frame then
          state.frame:close()
        end
        local buf = self.prompt and self.prompt.bufnr
        vim.schedule(function()
          if valid_buf(buf) then
            pcall(vim.api.nvim_buf_delete, buf, { force = true })
          end
        end)
      end,
      update = function()
        if state.frame and state.frame:valid() then
          state.frame:relayout()
        end
      end,
    })
  end
end

return M
