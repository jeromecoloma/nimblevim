-- A plugin first listed after startup (this module switched on live) loads at once, because the
-- FileType event that would load it has already fired for the open buffers.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

-- render-markdown.nvim attaches to a buffer on FileType, so the Markdown buffers open before it
-- loaded get that event again.
local function attach_open()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "markdown" then
      vim.api.nvim_exec_autocmds("FileType", { group = "RenderMarkdown", buffer = buf, modeline = false })
    end
  end
end

-- Numbers in table cells ("£4.50", "12", "30%") in the number colour, as render-markdown's own
-- handler runs too.
local function table_numbers(ctx)
  local marks = {}
  local query = vim.treesitter.query.parse("markdown", "(pipe_table_row (pipe_table_cell) @cell)")
  for _, node in query:iter_captures(ctx.root, ctx.buf) do
    local row, col = node:start()
    local text = vim.treesitter.get_node_text(node, ctx.buf)
    local first, word, last = text:match("^%s*()(%S.-)()%s*$")
    if word and word:find("^[^%w%s]*%d[%d.,]*%%?$") then
      marks[#marks + 1] = {
        conceal = false,
        start_row = row,
        start_col = col + first - 1,
        opts = { end_col = col + last - 1, hl_group = "Number", priority = 150 },
      }
    end
  end
  return marks
end

-- A code block's language after its file-type icon, the icon in the type's colour and the name
-- muted, on the block's background: render-markdown gives both one colour, so this draws over its
-- fence row.
local function code_languages(ctx)
  local icons = require("nimblevim.ui.icons")
  local marks = {}
  local query = vim.treesitter.query.parse(
    "markdown",
    "(fenced_code_block (fenced_code_block_delimiter) @delim . (info_string (language) @lang))"
  )
  local col
  for id, node in query:iter_captures(ctx.root, ctx.buf) do
    if query.captures[id] == "delim" then
      col = select(2, node:start())
    elseif col then
      local row = node:start()
      local lang = vim.treesitter.get_node_text(node, ctx.buf)
      local icon = icons.filetype(lang)
      marks[#marks + 1] = {
        conceal = true,
        start_row = row,
        start_col = col,
        opts = {
          virt_text = {
            { icon.glyph .. " ", { icon.hl, "RenderMarkdownCode" } },
            { lang, { "RenderMarkdownCodeInfo", "RenderMarkdownCode" } },
          },
          virt_text_pos = "overlay",
          priority = 5000,
        },
      }
    end
  end
  return marks
end

-- Every link gets the one link icon, whatever its address: render-markdown's own address patterns
-- each keep their pattern and take it.
local function link_icons(icon)
  local ok, settings = pcall(require, "render-markdown.settings")
  local custom = {}
  for name, item in pairs(ok and settings.link and settings.link.default.custom or {}) do
    custom[name] = vim.tbl_extend("force", item, { icon = icon })
  end
  return custom
end

local function opts()
  local icons = require("nimblevim.ui.icons")
  local function icon(name)
    return icons.get(name).glyph
  end
  local link = icon("markdown.link") .. " "
  return {
    -- The fence rows keep the block's background, the opening one with the language's icon and
    -- name (code_languages).
    code = {
      sign = false,
      width = "block",
      right_pad = 1,
      border = "thick",
      language_icon = false,
      highlight_language = "RenderMarkdownCodeInfo",
    },
    -- The marker becomes its level's icon in the level's colour, the text after it in that colour
    -- too, with no background. Levels 4 to 6 have no icon and keep their marker.
    heading = {
      sign = false,
      position = "inline",
      icons = {
        icon("markdown.heading_1") .. " ",
        icon("markdown.heading_2") .. " ",
        icon("markdown.heading_3") .. " ",
        "#### ",
        "##### ",
        "###### ",
      },
      foregrounds = {
        icons.get("markdown.heading_1").hl,
        icons.get("markdown.heading_2").hl,
        icons.get("markdown.heading_3").hl,
        "RenderMarkdownH4",
        "RenderMarkdownH5",
        "RenderMarkdownH6",
      },
      backgrounds = {},
    },
    bullet = {
      icons = { icon("markdown.bullet"), icon("markdown.bullet_2") },
      highlight = icons.get("markdown.bullet").hl,
    },
    -- A task is a checkbox in place of its bullet: done in leaf green, open muted.
    checkbox = {
      right_pad = 0,
      unchecked = { icon = icon("mark.off") .. " ", highlight = icons.get("mark.off").hl },
      checked = { icon = icon("mark.on") .. " ", highlight = icons.get("mark.on").hl },
    },
    quote = { icon = icon("markdown.quote"), highlight = icons.get("markdown.quote").hl },
    link = {
      hyperlink = link,
      highlight = icons.get("markdown.link").hl,
      custom = link_icons(link),
    },
    -- The table's top and bottom lines go between the rows, not over the blank lines.
    pipe_table = { border_virtual = true },
    custom_handlers = {
      markdown = {
        extends = true,
        parse = function(ctx)
          return vim.list_extend(table_numbers(ctx), code_languages(ctx))
        end,
      },
    },
  }
end

return {
  id = "tools.markdown-render",
  name = "Markdown rendering",
  group = "Tools",
  default = true,
  needs = { "editor.syntax" },
  plugins = function()
    return {
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "markdown", "markdown_inline" } } },
      now_if_live({
        "MeanderingProgrammer/render-markdown.nvim",
        ft = "markdown",
        cmd = "RenderMarkdown",
        opts = opts,
        config = function(_, opts)
          require("render-markdown").setup(opts)
          attach_open()
        end,
      }),
    }
  end,
}
