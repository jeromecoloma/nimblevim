-- A plugin first listed after startup (this module switched on live) loads at once, because the
-- events that would load it have already fired for the open buffers.
local function now_if_live(spec)
  if vim.v.vim_did_enter == 1 then
    spec.lazy = false
  end
  return spec
end

return {
  id = "editor.lsp",
  name = "Language servers and tool installer",
  group = "Editor",
  default = true,
  keys = {
    {
      "n",
      "gd",
      function()
        require("nimblevim.util.lsp").definition()
      end,
      desc = "Go to definition",
    },
    {
      "n",
      "<leader>rn",
      function()
        vim.lsp.buf.rename()
      end,
      desc = "Rename",
    },
    { "n", "<leader>lr", "<cmd>LspRestart<cr>", desc = "Restart the language server" },
  },
  plugins = function()
    return {
      now_if_live({
        "neovim/nvim-lspconfig",
        event = { "BufReadPre", "BufNewFile" },
        cmd = { "LspInfo", "LspStart", "LspStop", "LspRestart", "LspLog" },
        dependencies = { "mason-org/mason.nvim" },
        opts = { servers = {} },
        config = function(_, opts)
          require("nimblevim.util.lsp").setup(opts)
        end,
      }),
      now_if_live({
        "mason-org/mason.nvim",
        event = "VeryLazy",
        cmd = { "Mason", "MasonInstall", "MasonUninstall", "MasonUninstallAll", "MasonUpdate", "MasonLog" },
        opts = { ui = require("nimblevim.ui.managers").mason },
        config = function(_, opts)
          require("mason").setup(opts)
          require("nimblevim.util.mason").start()
        end,
      }),
    }
  end,
}
