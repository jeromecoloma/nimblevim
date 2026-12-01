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
        opts = {
          -- The fence rows keep the block's background, the opening one with the language's name.
          code = {
            sign = false,
            width = "block",
            right_pad = 1,
            border = "thick",
            language_icon = false,
            highlight_language = "RenderMarkdownCodeInfo",
          },
          -- The marker stays, in its level's colour (RenderMarkdownH1..6), with no background.
          heading = {
            sign = false,
            icons = { "# ", "## ", "### ", "#### ", "##### ", "###### " },
            backgrounds = {},
          },
          -- The table's top and bottom lines go between the rows, not over the blank lines.
          pipe_table = { border_virtual = true },
          checkbox = { enabled = false },
          custom_handlers = { markdown = { extends = true, parse = table_numbers } },
        },
        config = function(_, opts)
          require("render-markdown").setup(opts)
          attach_open()
        end,
      }),
    }
  end,
}
