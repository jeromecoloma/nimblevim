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
        dependencies = { "nvim-tree/nvim-web-devicons" },
        opts = {
          code = { sign = false, width = "block", right_pad = 1 },
          heading = { sign = false, icons = {} },
          checkbox = { enabled = false },
        },
        config = function(_, opts)
          require("render-markdown").setup(opts)
          attach_open()
        end,
      }),
    }
  end,
}
