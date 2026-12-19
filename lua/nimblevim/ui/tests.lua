-- The test runner's sidebar and output, a neotest consumer in place of neotest's summary. The
-- sidebar is a column on the right: "Tests" with the counts of the results, the tree of tests with
-- folder, file and status icons and a status word at the right of each file and test, and the last
-- run's size and time under it. A test's output shows in a frame over the editor, the terminal
-- inside a deep box. Pass and fail also show in the gutter of the test's file, on its first line.
--
--   local tests = require("nimblevim.ui.tests")
--   require("neotest").setup({ consumers = { nimble_tests = tests.consumer },
--     summary = { enabled = false }, output = { open_on_run = false } })
--   tests.toggle()
local M = {}

-- Drawn 55 wide, the separator left of it in the editor colour (ui/separator.lua), as the outline.
M.width = 55
M.filetype = "nimbletests"
-- The output frame as drawn at 150 x 42: 84 x 16, 10 cells from the left, its last row 2 rows
-- above the screen's last.
M.output_width = 84
M.output_height = 16
M.output_at = { bottom = 2, left = 10 }
-- The box's padding around the output: rows above and below, cells left and right.
M.box_rows = 1
M.box_cols = 2

local list = require("nimblevim.ui.plugin_list")
local icons = require("nimblevim.ui.icons")

local PAD = list.pad
local ns = vim.api.nvim_create_namespace("nimblevim.tests")
local sel_ns = vim.api.nvim_create_namespace("nimblevim.tests.selected")
-- Read by the gutter (config/options.lua) by this name.
M.sign_ns = vim.api.nvim_create_namespace("nimblevim.tests.signs")
local group = vim.api.nvim_create_augroup("nimblevim.tests", { clear = true })

local STATUS_HL = {
  passed = "NeotestPassed",
  failed = "NeotestFailed",
  skipped = "NeotestSkipped",
  running = "NeotestRunning",
}
local NAME_HL = { dir = "NeotestDir", namespace = "NeotestNamespace" }
-- A test's icon by its status; a test not run yet waits.
local STATUS_ICON = {
  passed = "diagnostic.ok",
  failed = "diagnostic.error",
  skipped = "mark.none",
  running = "mark.running",
}

local KEYROW = {
  { "r", "run" },
  { "o", "output" },
  { "i", "go to test" },
  { "J", "next failed" },
  { "w", "watch" },
  { "<CR>", "expand" },
  { "?", "all keys", right = true },
}

local client
-- win, buf, source (the window tests open in), snap ({ adapter, tree, results, running }), rows,
-- open ({ [id] = bool } set by enter), focused (the file in the editor), started, runs (latest
-- at the end: { root, adapter, start, tests, seconds }), out ({ frame, win, id } of the output)
local st = { open = {}, runs = {} }

local function valid(win)
  return win and vim.api.nvim_win_is_valid(win)
end

-- Rows -----------------------------------------------------------------------------------------

local function status_of(node, results, running)
  local pos = node:data()
  if pos.type == "dir" then
    return nil
  end
  if running(pos.id) then
    return "running"
  end
  if pos.type == "test" then
    return results[pos.id] and results[pos.id].status or nil
  end
  local any, failed, run, skipped = false, false, false, true
  for _, n in node:iter_nodes() do
    local p = n:data()
    if p.type == "test" then
      any = true
      if running(p.id) then
        run = true
      end
      local r = results[p.id]
      if r and r.status == "failed" then
        failed = true
      end
      if not r or r.status ~= "skipped" then
        skipped = false
      end
    end
  end
  if run then
    return "running"
  elseif failed then
    return "failed"
  elseif results[pos.id] then
    return results[pos.id].status
  elseif any and skipped then
    return "skipped"
  end
end

local function has_result(node, results)
  for _, n in node:iter_nodes() do
    if results[n:data().id] then
      return true
    end
  end
  return false
end

-- Whether a row's children show: enter decides; until then folders and groups are open, and a
-- file is open when it is the one in the editor or has results.
local function is_open(node, results, state)
  local pos = node:data()
  if state.open[pos.id] ~= nil then
    return state.open[pos.id]
  end
  if pos.type ~= "file" then
    return true
  end
  return pos.path == state.focused or has_result(node, results)
end

-- The visible rows of every adapter's tree, root left out: { id, adapter, type, name, path,
-- range, depth, expandable, open, status, text, name_col }.
function M.rows(snap, state)
  state = state or st
  local rows = {}
  for _, s in ipairs(snap or {}) do
    local results = s.results or {}
    local running = s.running or function()
      return false
    end
    local function add(node, depth)
      local pos = node:data()
      local children = node:children()
      local expandable = #children > 0
      local open = expandable and is_open(node, results, state)
      local status = status_of(node, results, running)
      local lead = (" "):rep(2 * depth)
      local text = lead .. (expandable and icons.chunk(open and "chevron.open" or "chevron.closed")[1] or "  ")
      local icon
      if pos.type == "dir" then
        icon = icons.folder(open and "open" or "closed")
      elseif pos.type == "file" then
        icon = icons.file(pos.path)
      elseif pos.type == "test" then
        icon = icons.get(STATUS_ICON[status] or "mark.pending")
      else
        icon = icons.get("kind.namespace")
      end
      local icon_col = #text
      text = text .. icon.glyph .. " "
      rows[#rows + 1] = {
        id = pos.id,
        adapter = s.adapter,
        type = pos.type,
        name = pos.name,
        path = pos.path,
        range = pos.range,
        depth = depth,
        expandable = expandable,
        open = open,
        status = status,
        arrow = expandable and #lead or nil,
        icon = { col = icon_col, end_col = icon_col + #icon.glyph, hl = icon.hl },
        name_col = #text,
        text = text .. pos.name,
      }
      if open then
        for _, child in ipairs(children) do
          add(child, depth + 1)
        end
      end
    end
    for _, child in ipairs(s.tree:children()) do
      add(child, 0)
    end
  end
  return rows
end

-- The counts by status of every test: { tests, passed, failed, skipped, running }.
function M.counts(snap)
  local c = { tests = 0, passed = 0, failed = 0, skipped = 0, running = 0 }
  for _, s in ipairs(snap or {}) do
    local results = s.results or {}
    for _, node in s.tree:iter_nodes() do
      local pos = node:data()
      if pos.type == "test" then
        c.tests = c.tests + 1
        local r = results[pos.id]
        if s.running and s.running(pos.id) then
          c.running = c.running + 1
        elseif r and c[r.status] then
          c[r.status] = c[r.status] + 1
        end
      end
    end
  end
  return c
end

local function plural(n, word)
  return ("%d %s%s"):format(n, word, n == 1 and "" or "s")
end

-- The title's meta: the counts there are, coloured, or the number of tests before a run.
function M.meta(c)
  local out = {}
  for _, status in ipairs({ "passed", "failed", "skipped", "running" }) do
    if c[status] > 0 then
      if #out > 0 then
        out[#out + 1] = { "  " }
      end
      out[#out + 1] = { ("%d %s"):format(c[status], status), STATUS_HL[status] }
    end
  end
  if #out == 0 and c.tests > 0 then
    out[1] = { plural(c.tests, "test"), "NimbleListMeta" }
  end
  return out
end

-- The footer's right side for the last run: "2 tests in 0.08s".
function M.last_run(run)
  if not run then
    return "not run yet"
  elseif not run.seconds then
    return "running " .. plural(run.tests, "test")
  end
  return ("%s in %.2fs"):format(plural(run.tests, "test"), run.seconds)
end

-- Drawing --------------------------------------------------------------------------------------

local FIRST = 1 -- the buffer line of the first row (0-based)

local function row_at_cursor()
  if not (valid(st.win) and st.rows) then
    return nil
  end
  local lnum = vim.api.nvim_win_get_cursor(st.win)[1] - 1
  return st.rows[lnum - FIRST + 1]
end

-- The selected test's name in the selection's bright text.
local function mark_selected()
  if not (st.buf and vim.api.nvim_buf_is_valid(st.buf)) then
    return
  end
  vim.api.nvim_buf_clear_namespace(st.buf, sel_ns, 0, -1)
  local row = row_at_cursor()
  if row and row.type == "test" then
    local lnum = vim.api.nvim_win_get_cursor(st.win)[1] - 1
    vim.api.nvim_buf_set_extmark(st.buf, sel_ns, lnum, row.name_col, {
      end_col = #row.text,
      hl_group = "NimbleSelect",
      priority = 300,
    })
  end
end

local function index_of(id)
  for i, row in ipairs(st.rows or {}) do
    if row.id == id then
      return i
    end
  end
end

-- The row to select while none is: the test under the cursor in the editor, else the file there,
-- else the first row.
local function initial_row()
  local path, real, line
  if valid(st.source) then
    path = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(st.source))
    real = vim.uv.fs_realpath(path)
    line = vim.api.nvim_win_get_cursor(st.source)[1] - 1
  end
  local found
  for i, row in ipairs(st.rows) do
    if row.path and (row.path == path or row.path == real) then
      local r = row.range
      if row.type == "file" or (r and line and r[1] <= line and r[3] >= line) then
        found = i
      end
    end
  end
  return found or 1
end

local function render()
  local buf = st.buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  local keep = row_at_cursor()
  st.rows = M.rows(st.snap)
  local title = icons.get("ui.test").glyph .. " "
  local lines = { title .. "Tests" }
  for _, row in ipairs(st.rows) do
    lines[#lines + 1] = row.text
  end
  if #st.rows == 0 then
    lines[#lines + 1] = st.started and "No tests found" or "Looking for tests"
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false

  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local meta = M.meta(M.counts(st.snap))
  vim.api.nvim_buf_set_extmark(buf, ns, 0, 0, { end_col = #title, hl_group = "NimbleIconMuted" })
  vim.api.nvim_buf_set_extmark(buf, ns, 0, #title, {
    end_col = #lines[1],
    hl_group = "NimbleListTitle",
    virt_text = vim.list_extend(meta, { { (" "):rep(PAD) } }),
    virt_text_pos = "right_align",
    virt_lines = { { { "", "NimbleList" } } },
  })
  for i, row in ipairs(st.rows) do
    local lnum = FIRST + i - 1
    if row.arrow then
      vim.api.nvim_buf_set_extmark(buf, ns, lnum, row.arrow, {
        end_col = row.icon.col - 1,
        hl_group = "NimbleIconMuted",
      })
    end
    vim.api.nvim_buf_set_extmark(buf, ns, lnum, row.icon.col, {
      end_col = row.icon.end_col,
      hl_group = row.icon.hl,
      priority = 200,
    })
    if NAME_HL[row.type] then
      vim.api.nvim_buf_set_extmark(buf, ns, lnum, row.name_col, {
        end_col = #row.text,
        hl_group = NAME_HL[row.type],
        priority = 200,
      })
    end
    local right = {}
    local watch = package.loaded["neotest"] and require("neotest").watch
    if watch and watch.is_watching(row.id) then
      right = { { "watching", "NeotestWatching" }, { "  " } }
    end
    if row.status then
      right[#right + 1] = { row.status, STATUS_HL[row.status] }
    end
    if #right > 0 then
      right[#right + 1] = { (" "):rep(PAD) }
      vim.api.nvim_buf_set_extmark(buf, ns, lnum, 0, {
        virt_text = right,
        virt_text_pos = "right_align",
        hl_mode = "combine",
      })
    end
  end
  if #st.rows == 0 then
    vim.api.nvim_buf_set_extmark(buf, ns, FIRST, 0, { end_col = #lines[2], hl_group = "NimbleListMeta" })
  end
  -- Under the last row: a blank row, then the last run.
  local width = (valid(st.win) and vim.api.nvim_win_get_width(st.win) or M.width) - PAD
  local done = M.last_run(st.runs[#st.runs])
  local last = icons.chunk(icons.heading("Last run"))
  local gap = math.max(1, width - 2 - #"Last run" - vim.api.nvim_strwidth(done) - PAD)
  vim.api.nvim_buf_set_extmark(buf, ns, #lines - 1, 0, {
    virt_lines = {
      { { "", "NimbleList" } },
      { last, { "Last run", "NimbleListTitle" }, { (" "):rep(gap), "NimbleList" }, { done, "NimbleListMeta" } },
    },
  })

  if valid(st.win) then
    local target = keep and index_of(keep.id) or (not keep and st.rows[1] and initial_row())
    if target then
      vim.api.nvim_win_set_cursor(st.win, { FIRST + target, 0 })
    end
  end
  mark_selected()
end

-- Gutter ---------------------------------------------------------------------------------------

-- The status icon of each test that has one, on its first line in every loaded buffer of its file.
local signed = {}
local function place_signs()
  local before = signed
  for buf in pairs(signed) do
    if vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_clear_namespace(buf, M.sign_ns, 0, -1)
    end
  end
  signed = {}
  local bufs = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_buf_get_name(buf) or ""
    if name ~= "" then
      bufs[vim.uv.fs_realpath(name) or name] = buf
    end
  end
  for _, s in ipairs(st.snap or {}) do
    local results = s.results or {}
    for _, node in s.tree:iter_nodes() do
      local pos = node:data()
      local buf = pos.type == "test" and pos.range and bufs[pos.path]
      if buf then
        local status = s.running and s.running(pos.id) and "running" or (results[pos.id] or {}).status
        local icon = STATUS_ICON[status] and icons.get(STATUS_ICON[status])
        if icon and pos.range[1] < vim.api.nvim_buf_line_count(buf) then
          vim.api.nvim_buf_set_extmark(buf, M.sign_ns, pos.range[1], 0, {
            sign_text = icon.glyph,
            sign_hl_group = icon.hl,
          })
          signed[buf] = true
        end
      end
    end
  end
  -- The gutter of a file that gained or lost its marks takes or gives up the cells for them.
  local gutter = require("nimblevim.ui.gutter")
  for buf in pairs(vim.tbl_extend("force", before, signed)) do
    if before[buf] ~= signed[buf] then
      gutter.refresh(buf)
    end
  end
end

-- Reads the trees and results from neotest (in its async context), then draws the gutter and,
-- while open, the sidebar.
local busy, again = false, false
local function refresh()
  if not client then
    return
  end
  if busy then
    again = true
    return
  end
  busy = true
  local function collect()
    local snap = {}
    for _, id in ipairs(client:get_adapters()) do
      local tree = client:get_position(nil, { adapter = id })
      if tree then
        snap[#snap + 1] = {
          adapter = id,
          tree = tree,
          results = client:get_results(id),
          running = function(pos_id)
            return client:is_running(pos_id, { adapter = id })
          end,
        }
      end
    end
    return snap
  end
  local function done(snap)
    busy = false
    st.snap = snap
    place_signs()
    render()
    if again then
      again = false
      refresh()
    end
  end
  local ok, nio = pcall(require, "nio")
  if not ok then
    return done(collect())
  end
  nio.run(function()
    local good, snap = pcall(collect)
    vim.schedule(function()
      done(good and snap or st.snap)
    end)
  end)
end

-- Output ---------------------------------------------------------------------------------------

local function close_output()
  if st.out and st.out.frame:valid() then
    st.out.frame:close()
  end
  st.out = nil
end

local function well(l)
  local fill = { { (" "):rep(math.max(0, l.body.width - 2 * l.pad)), "NimbleTerm" } }
  local rows = {}
  for i = 1, l.body.height do
    rows[i] = fill
  end
  return rows
end

local function place(l)
  return {
    relative = "editor",
    row = l.body.row + M.box_rows,
    col = l.body.col + l.pad + M.box_cols,
    width = math.max(1, l.body.width - 2 * (l.pad + M.box_cols)),
    height = math.max(1, l.body.height - 2 * M.box_rows),
  }
end

-- Closes the frame once the cursor moves elsewhere, as neotest's own popup does: to another
-- row of the sidebar, another place in a file, another window.
local function close_when_moved(f, id)
  local from = vim.api.nvim_get_current_win()
  local at = vim.api.nvim_win_get_cursor(from)
  vim.api.nvim_create_autocmd({ "CursorMoved", "WinEnter", "InsertEnter" }, {
    group = f.group,
    callback = function(ev)
      local win = vim.api.nvim_get_current_win()
      if vim.tbl_contains(f.wins, win) then
        return
      end
      if ev.event == "CursorMoved" then
        if win == st.win then
          local row = row_at_cursor()
          if row and row.id == id then
            return
          end
        elseif win == from and vim.deep_equal(vim.api.nvim_win_get_cursor(win), at) then
          return
        end
      end
      vim.schedule(function()
        if st.out and st.out.frame == f then
          close_output()
        end
      end)
    end,
  })
end

-- The width of the box's text: tests run in a terminal this wide, so their output fits it.
function M.output_columns()
  return M.output_width - 2 - 2 * (require("nimblevim.ui.frame").pad + M.box_cols)
end

-- Pest's red "FAILED" badge, its two leading cells and the cell after it, as drawn: the fail icon
-- and "FAILED" in red, the name two cells on. Colours from the theme, as 24-bit escapes.
local function fail_icon(data)
  local role = icons.get("diagnostic.error")
  local fg = vim.api.nvim_get_hl(0, { name = role.hl, link = false }).fg
  local red = fg
      and ("\27[38;2;%d;%d;%dm"):format(bit.rshift(fg, 16), bit.band(bit.rshift(fg, 8), 255), bit.band(fg, 255))
    or "\27[31m"
  local mark = red .. role.glyph .. "\27[39m " .. red .. "\27[1mFAILED\27[22;39m  "
  return (data:gsub("  \27%[[%d;]*41[%d;]*m FAILED \27%[[%d;]*m ", function()
    return mark
  end))
end

local function read(path)
  local file = path and io.open(path, "rb")
  if not file then
    return nil
  end
  local data = file:read("*a")
  file:close()
  return data
end

-- Shows the output of a position in the frame, as a terminal in the box; enter: focus it. Shown
-- already: focus it. quiet: no warning when there is none. A terminal shorter than the output it
-- is sent at once loses rows (neotest's own popup too), so the terminal takes it in at its full
-- length in a hidden window that then shrinks into the box.
function M.output(id, adapter, name, enter, quiet)
  if st.out and st.out.frame:valid() and st.out.id == id then
    vim.api.nvim_set_current_win(st.out.win)
    return
  end
  close_output()
  local result = client and (client:get_results(adapter) or {})[id]
  local data = read(result and result.output)
  if not data then
    if not quiet then
      vim.notify("No output for " .. name, vim.log.levels.WARN)
    end
    return
  end
  local chan
  local f = require("nimblevim.ui.frame").open({
    width = M.output_width,
    height = M.output_height,
    at = M.output_at,
    title = "Test output",
    icon = icons.heading("Test output"),
    count = name,
    backdrop = false,
    filetype = "nimbletestoutput",
    on_close = function()
      pcall(vim.fn.chanclose, chan)
    end,
    on_resize = function(f)
      f:set_body(well(f.layout))
      if st.out and st.out.frame == f and valid(st.out.win) then
        vim.api.nvim_win_set_config(st.out.win, place(f.layout))
      end
    end,
  })
  f:set_body(well(f.layout))
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.b[buf].miniindentscope_disable = true
  local box = place(f.layout)
  local _, rows = data:gsub("\n", "")
  local win = vim.api.nvim_open_win(
    buf,
    false,
    vim.tbl_extend("force", box, {
      height = math.max(box.height, math.min(rows + 1, 1000)),
      hide = true,
      style = "minimal",
      zindex = 51,
      noautocmd = true,
    })
  )
  vim.wo[win].winhighlight = "Normal:NimbleTerm,NormalNC:NimbleTerm,NormalFloat:NimbleTerm"
  vim.wo[win].wrap = false
  vim.wo[win].scrolloff = 0
  f:attach(win)
  st.out = { frame = f, win = win, id = id }

  chan = vim.api.nvim_open_term(buf, {})
  data = fail_icon(data)
  vim.api.nvim_chan_send(chan, data:find("\r\n") and data or (data:gsub("\n", "\r\n")))
  vim.bo[buf].filetype = "neotest-output"
  for _, lhs in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", lhs, close_output, { buffer = buf, nowait = true, silent = true })
  end
  vim.api.nvim_create_autocmd("TermEnter", { buffer = buf, command = "stopinsert" })
  -- Into the box, the failure first: Pest prints it after the list of tests.
  vim.defer_fn(function()
    if not valid(win) then
      return
    end
    vim.api.nvim_win_set_config(win, vim.tbl_extend("force", place(f.layout), { hide = false }))
    vim.schedule(function()
      for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
        if valid(win) and line:find("FAILED", 1, true) then
          vim.fn.win_execute(win, ("normal! %dGzt"):format(i))
          break
        end
      end
    end)
  end, 50)
  if enter then
    vim.api.nvim_set_current_win(win)
  end
  close_when_moved(f, id)
end

-- After a run, the output of the failed test under the cursor, in the sidebar or in its file.
local function show_failed(adapter_id, results)
  local win = vim.api.nvim_get_current_win()
  if win == st.win then
    local row = row_at_cursor()
    if row and results[row.id] and results[row.id].status == "failed" then
      M.output(row.id, row.adapter, row.name, false, true)
    end
    return
  end
  local path = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
  path = vim.uv.fs_realpath(path) or path
  local line = vim.api.nvim_win_get_cursor(win)[1] - 1
  require("nio").run(function()
    local tree = client:get_position(path, { adapter = adapter_id })
    if not tree then
      return
    end
    local hit
    for _, node in tree:iter_nodes() do
      local pos = node:data()
      local range = node:closest_value_for("range")
      local r = results[pos.id]
      if pos.type == "test" and r and r.status == "failed" and range and range[1] <= line and range[3] >= line then
        hit = pos
      end
    end
    if hit then
      vim.schedule(function()
        M.output(hit.id, adapter_id, hit.name, false, true)
      end)
    end
  end)
end

-- Keys -----------------------------------------------------------------------------------------

local function run()
  local row = row_at_cursor()
  local neotest = require("neotest")
  if row then
    return neotest.run.run({ row.id, adapter = row.adapter })
  end
  for _, s in ipairs(st.snap or {}) do
    neotest.run.run({ s.tree:data().id, adapter = s.adapter })
  end
end

local function output()
  local row = row_at_cursor()
  if row then
    M.output(row.id, row.adapter, row.name)
  end
end

-- The window a file opens in: the last one used, else a new one left of the sidebar.
local function source_win()
  if valid(st.source) then
    return st.source
  end
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if w ~= st.win and vim.api.nvim_win_get_config(w).relative == "" then
      return w
    end
  end
  return vim.api.nvim_open_win(0, false, { split = "left", win = st.win })
end

local function go()
  local row = row_at_cursor()
  if not row or row.type == "dir" then
    return
  end
  local win = source_win()
  vim.api.nvim_set_current_win(win)
  vim.cmd.edit(vim.fn.fnameescape(row.path))
  if row.type ~= "file" and row.range then
    vim.api.nvim_win_set_cursor(win, { row.range[1] + 1, row.range[2] })
    vim.cmd("normal! zvzz")
  end
end

local function next_failed(step)
  return function()
    if not st.rows then
      return
    end
    local cur = vim.api.nvim_win_get_cursor(st.win)[1] - FIRST
    local i = cur + step
    while i >= 1 and i <= #st.rows do
      if st.rows[i].status == "failed" then
        return vim.api.nvim_win_set_cursor(st.win, { FIRST + i, 0 })
      end
      i = i + step
    end
  end
end

local function watch()
  local row = row_at_cursor()
  local neotest = require("neotest")
  if row and neotest.watch then
    neotest.watch.toggle({ row.id, adapter = row.adapter })
    vim.defer_fn(refresh, 100)
  end
end

local function expand()
  local row = row_at_cursor()
  if row and row.expandable then
    st.open[row.id] = not row.open
    render()
  end
end

local ALL_KEYS = {
  { "r", "run the tests of the row" },
  { "o", "show the output" },
  { "i", "go to the test" },
  { "J", "next failed" },
  { "K", "previous failed" },
  { "w", "watch: run again on save" },
  { "<CR>", "expand or collapse" },
  { "q", "close" },
}

local function all_keys()
  local frame = require("nimblevim.ui.frame")
  local label = require("nimblevim.panel.ui").label
  local body = {}
  for _, k in ipairs(ALL_KEYS) do
    local key = label(k[1])
    body[#body + 1] =
      { { key, "NimbleKey" }, { (" "):rep(8 - vim.fn.strdisplaywidth(key)) }, { k[2], "NimbleKeyLabel" } }
  end
  local f = frame.open({ width = 44, body_height = #body, title = "Test keys", body = body, enter = true })
  f:map("q", function()
    f:close()
  end)
  f:map("<Esc>", function()
    f:close()
  end)
end

-- Window ---------------------------------------------------------------------------------------

local function new_buffer()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.bo[buf].modifiable = false
  vim.b[buf].miniindentscope_disable = true
  vim.bo[buf].filetype = M.filetype
  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, silent = true })
  end
  map("r", run)
  map("o", output)
  map("i", go)
  map("J", next_failed(1))
  map("K", next_failed(-1))
  map("w", watch)
  map("<CR>", expand)
  map("q", M.close)
  map("?", all_keys)
  vim.api.nvim_create_autocmd("CursorMoved", { group = group, buffer = buf, callback = mark_selected })
  return buf
end

function M.is_open()
  return valid(st.win)
end

function M.win()
  return M.is_open() and st.win or nil
end

-- For tests: the output frame and the window of its terminal, while shown.
function M.output_frame()
  return st.out and st.out.frame:valid() and st.out.frame or nil, st.out and st.out.win
end

-- Opens the sidebar on the right; focus moves into it unless stay is true.
function M.open(stay)
  if valid(st.win) then
    if not stay then
      vim.api.nvim_set_current_win(st.win)
    end
    return
  end
  local cur = vim.api.nvim_get_current_win()
  local source = st.source
  if vim.api.nvim_win_get_config(cur).relative == "" and vim.bo.buftype == "" then
    source = cur
    local name = vim.api.nvim_buf_get_name(0)
    st.focused = name ~= "" and (vim.uv.fs_realpath(name) or name) or st.focused
  end
  st.buf = new_buffer()
  -- Entered after the split, so its WinEnter sees the sidebar, not the file it was split from.
  st.win = vim.api.nvim_open_win(st.buf, false, { split = "right", win = -1, width = M.width })
  st.source = source
  local wo = vim.wo[st.win]
  wo.list = false
  wo.wrap = false
  wo.spell = false
  wo.colorcolumn = ""
  wo.winfixwidth = true
  wo.winfixbuf = true
  wo.winbar = " "
  list.window(st.win)
  -- Its bar sits in its first column, right after the file window's separator (ui/separator.lua).
  vim.w[st.win].nimble_open_edge = true
  if not stay then
    vim.api.nvim_set_current_win(st.win)
  end
  render()
  refresh()
end

function M.close()
  close_output()
  if valid(st.win) then
    local others = vim.tbl_filter(function(w)
      return w ~= st.win and vim.api.nvim_win_get_config(w).relative == ""
    end, vim.api.nvim_tabpage_list_wins(0))
    if #others == 0 then
      return vim.cmd.quit()
    end
    vim.api.nvim_win_close(st.win, true)
  end
  st.win, st.buf, st.rows = nil, nil, nil
end

function M.toggle()
  if M.is_open() then
    M.close()
  else
    M.open()
  end
end

-- Consumer -------------------------------------------------------------------------------------

-- Called by neotest.setup() with its client.
function M.consumer(c)
  client = c
  local function changed()
    vim.schedule(refresh)
  end
  client.listeners.discover_positions = changed
  client.listeners.starting = changed
  client.listeners.started = function()
    st.started = true
    changed()
  end
  client.listeners.test_file_focused = function(_, path)
    st.focused = path
    changed()
  end
  client.listeners.run = function(adapter_id, root_id)
    local tests = 0
    local tree = client:get_position(root_id, { adapter = adapter_id })
    if tree then
      for _, pos in tree:iter() do
        if pos.type == "test" then
          tests = tests + 1
        end
      end
    end
    st.runs[#st.runs + 1] = { root = root_id, adapter = adapter_id, start = vim.uv.hrtime(), tests = tests }
    if #st.runs > 20 then
      table.remove(st.runs, 1)
    end
    changed()
  end
  -- A run is done when its final results come, which hold its root.
  client.listeners.results = function(adapter_id, results, partial)
    if not partial then
      for _, run in ipairs(st.runs) do
        if not run.seconds and run.adapter == adapter_id and results[run.root] then
          run.seconds = (vim.uv.hrtime() - run.start) / 1e9
        end
      end
    end
    changed()
    if not partial then
      vim.schedule(function()
        show_failed(adapter_id, results)
      end)
    end
  end
  return M
end

local function setup()
  vim.api.nvim_create_autocmd("BufReadPost", {
    group = group,
    callback = function()
      if st.snap then
        place_signs()
      end
    end,
  })
  vim.api.nvim_create_autocmd("WinEnter", {
    group = group,
    callback = function()
      local win = vim.api.nvim_get_current_win()
      local buf = vim.api.nvim_win_get_buf(win)
      if win ~= st.win and vim.api.nvim_win_get_config(win).relative == "" and vim.bo[buf].buftype == "" then
        st.source = win
      end
    end,
  })
  vim.api.nvim_create_autocmd("WinResized", {
    group = group,
    callback = function()
      if valid(st.win) and vim.tbl_contains(vim.v.event.windows or {}, st.win) then
        render()
      end
    end,
  })
  -- Quitting the last file window does not leave the sidebar alone on screen.
  vim.api.nvim_create_autocmd("QuitPre", {
    group = group,
    callback = function()
      local cur = vim.api.nvim_get_current_win()
      if not valid(st.win) or cur == st.win then
        return
      end
      for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if w ~= cur and w ~= st.win and vim.api.nvim_win_get_config(w).relative == "" then
          return
        end
      end
      close_output()
      vim.api.nvim_win_close(st.win, true)
    end,
  })
  -- The key row stays while the output has focus too (o on a row whose output shows), as drawn.
  require("nimblevim.ui.sidebar").watch(
    "tests",
    { filetype = { M.filetype, "neotest-output" }, title = "Tests", keys = KEYROW }
  )
end

setup()

return M
