-- markdown-toc only runs in a file that asks for a table of contents with <!-- toc -->.
local function has_toc(_, ctx)
  for _, line in ipairs(vim.api.nvim_buf_get_lines(ctx.buf, 0, -1, false)) do
    if line:find("<!%-%- toc %-%->") then
      return true
    end
  end
  return false
end

-- No markdownlint: Markdown lint warnings are off. Rendering is tools.markdown-render.
return {
  id = "lang.markdown",
  name = "Markdown",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  tools = { "marksman", "prettier", "markdown-toc" },
  plugins = function()
    return {
      { "neovim/nvim-lspconfig", opts = { servers = { marksman = {} } } },
      {
        "stevearc/conform.nvim",
        optional = true,
        opts = {
          formatters_by_ft = { markdown = { "prettier", "markdown-toc" } },
          formatters = { ["markdown-toc"] = { condition = has_toc } },
        },
      },
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "markdown", "markdown_inline" } } },
    }
  end,
}
