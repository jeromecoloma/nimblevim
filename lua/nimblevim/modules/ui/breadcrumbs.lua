-- A plugin first listed after startup (this module switched on live) loads at once. Its setup
-- puts the bar on the windows already open.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

-- The icon of a crumb (ui/icons.lua): the first folder's, the file's type, a symbol's kind or a
-- markdown heading's level. Other folders, and symbols of kinds the icon map has no icon for, have
-- none.
local function icon(symbol, first, from_path)
  local icons = require("nimblevim.ui.icons")
  if from_path then
    if symbol.name_hl == "DropBarKindDir" then
      return first and icons.folder() or nil
    end
    return icons.file(symbol.data and symbol.data.path or symbol.name)
  end
  local kind = (symbol.icon_hl or ""):match("^DropBarIconKind(%w+)$")
  local level = kind and kind:match("^MarkdownH(%d)$")
  if level then
    return icons.get("markdown.heading_" .. level)
  end
  local role = kind and icons.kind(kind)
  return role and (role.name ~= "kind.text" or kind == "Text") and role or nil
end

-- Cells around the crumbs: lined up with the text after the gutter (10 cells, or 8 without its icon
-- cells: ui/gutter.lua), one blank at the end. Each bar's left is set from its window's gutter.
local PADDING = { left = 10, right = 1 }
local SEPARATOR = " › "

-- A row too long for its window: the first folders give way to one "…" that keeps the first
-- folder's icon, as few as it takes, so the folders after it keep their whole names (Split).
-- dropbar shortens what is still too long.
local function fold_folders(symbols, folders, win)
  local room = vim.api.nvim_win_get_width(win) - require("nimblevim.ui.gutter").cells(win) - PADDING.right
  local sep = vim.fn.strdisplaywidth(SEPARATOR)
  local widths, total = {}, 0
  for i, symbol in ipairs(symbols) do
    widths[i] = vim.fn.strdisplaywidth(symbol.icon .. symbol.name)
    total = total + widths[i] + (i > 1 and sep or 0)
  end
  if total <= room or folders == 0 then
    return symbols
  end
  local first = symbols[1]
  local more = first.icon .. "…"
  local gone = 0
  for k = 1, folders do
    gone = gone + widths[k] + (k > 1 and sep or 0)
    if total - gone + vim.fn.strdisplaywidth(more) <= room or k == folders then
      local out = {
        require("dropbar.bar").dropbar_symbol_t:new({
          icon = first.icon,
          icon_hl = first.icon_hl,
          name = "…",
          on_click = false,
        }),
      }
      for i = k + 1, #symbols do
        out[#out + 1] = symbols[i]
      end
      return out
    end
  end
end

-- The path row: folders, file, then the symbols around the cursor, all muted but the last, each
-- with its icon. A window that is not current shows the path only; the file's window beside a
-- sidebar, a list or a float that has focus counts as current. The last crumb is plain text in
-- every window, as drawn in Split. A symbol named as the one it sits in is one symbol told twice
-- (treesitter names a TypeScript type member's body, member and name all "name"): only the
-- innermost shows.
local function crumbs(sources)
  local path = require("dropbar.sources").path
  return {
    get_symbols = function(buf, win, cursor)
      local bar = require("dropbar.utils").bar.get({ buf = buf, win = win })
      if bar then
        bar.padding = { left = require("nimblevim.ui.gutter").cells(win), right = PADDING.right }
      end
      local current = win == require("nimblevim.ui.band").file_win()
      local symbols = {}
      local folders = 0
      local after_symbol = false
      for _, source in ipairs(sources) do
        if current or source == path then
          for _, symbol in ipairs(source.get_symbols(buf, win, cursor)) do
            local from_path = source == path
            if from_path and symbol.name_hl == "DropBarKindDir" and folders == #symbols then
              folders = folders + 1
            end
            local role = icon(symbol, #symbols == 0, from_path)
            symbol.icon = role and role.glyph .. " " or ""
            symbol.icon_hl = role and role.hl or nil
            if not from_path and after_symbol and symbols[#symbols].name == symbol.name then
              symbols[#symbols] = nil
            end
            symbols[#symbols + 1] = symbol
            after_symbol = not from_path
          end
        end
      end
      symbols = fold_folders(symbols, folders, win)
      for i, symbol in ipairs(symbols) do
        symbol.name_hl = i == #symbols and "NimbleCrumbLast" or "NimbleCrumb"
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
            icons = { enable = false, ui = { bar = { separator = SEPARATOR, extends = "…" } } },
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
              padding = PADDING,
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
          -- Another window became current, or a split came or went: the rows change. A gutter
          -- that changed its width (ui/gutter.lua) moves them.
          local group = vim.api.nvim_create_augroup("nimblevim.breadcrumbs", { clear = true })
          local function update()
            vim.schedule(function()
              require("dropbar.utils").bar.exec("update")
            end)
          end
          vim.api.nvim_create_autocmd({ "WinEnter", "WinNew", "WinClosed" }, { group = group, callback = update })
          vim.api.nvim_create_autocmd("User", { group = group, pattern = "NimbleGutterWidth", callback = update })
        end,
      }),
    }
  end,
}
