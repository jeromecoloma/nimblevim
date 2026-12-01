-- A plugin first listed after startup (this module switched on live) loads at once. Its setup
-- puts the bar on the windows already open.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

-- The window shows a path row (lists and sidebars have window bars of their own, a sidebar's blank
-- top row among them).
local function has_row(win)
  return vim.api.nvim_win_get_config(win).relative == "" and vim.wo[win].winbar:find("dropbar", 1, true) ~= nil
end

-- More than one window in the tab page has a path row.
local function split(win)
  local count = 0
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(vim.api.nvim_win_get_tabpage(win))) do
    if has_row(w) then
      count = count + 1
    end
  end
  return count > 1
end

-- The path row: folders, file, then the symbols around the cursor, all muted but the last. A
-- window that is not current shows the path only; the file's window beside a sidebar, a list or a
-- float that has focus counts as current. The last crumb is plain text in a window on its own, bright
-- and bold in the current window of a split.
local function crumbs(sources)
  local path = require("dropbar.sources").path
  return {
    get_symbols = function(buf, win, cursor)
      local current = win == require("nimblevim.ui.band").file_win()
      local symbols = {}
      for _, source in ipairs(sources) do
        if current or source == path then
          vim.list_extend(symbols, source.get_symbols(buf, win, cursor))
        end
      end
      local last = not current and "NimbleCrumb" or split(win) and "NimbleCrumbActive" or "NimbleCrumbLast"
      for i, symbol in ipairs(symbols) do
        symbol.name_hl = i == #symbols and last or "NimbleCrumb"
      end
      return symbols
    end,
  }
end

return {
  id = "ui.breadcrumbs",
  name = "Breadcrumb bar",
  group = "Look",
  default = true,
  plugins = function()
    return {
      now_if_live({
        "Bekaboo/dropbar.nvim",
        event = { "BufReadPost", "BufNewFile" },
        -- Only on files: not on terminals, panels or the panes of diffview://, fugitive:// and the like.
        -- dropbar's own rule decides the rest.
        opts = function()
          local configs = require("dropbar.configs")
          local default = configs.opts.bar.enable
          local sources = configs.opts.bar.sources
          return {
            icons = { enable = false, ui = { bar = { separator = " › ", extends = "…" } } },
            bar = {
              enable = function(buf, win, info)
                buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
                if not vim.api.nvim_buf_is_valid(buf) then
                  return false
                end
                if vim.bo[buf].buftype ~= "" or vim.api.nvim_buf_get_name(buf):match("^%a[%w+.-]*://") then
                  return false
                end
                return default(buf, win, info)
              end,
              -- Lined up with the text after the 10-cell gutter.
              padding = { left = 10, right = 3 },
              sources = function(buf, win)
                return { crumbs(sources(buf, win)) }
              end,
            },
            -- Crumbs from the language server stop at the function, as drawn: no variables.
            sources = {
              lsp = {
                valid_symbols = vim.tbl_filter(function(kind)
                  return kind ~= "Variable"
                end, configs.opts.sources.lsp.valid_symbols),
              },
            },
          }
        end,
        config = function(_, opts)
          require("dropbar").setup(opts)
          -- Another window became current, or a split came or went: the rows change look.
          vim.api.nvim_create_autocmd({ "WinEnter", "WinNew", "WinClosed" }, {
            group = vim.api.nvim_create_augroup("nimblevim.breadcrumbs", { clear = true }),
            callback = function()
              vim.schedule(function()
                require("dropbar.utils").bar.exec("update")
              end)
            end,
          })
        end,
      }),
    }
  end,
}
