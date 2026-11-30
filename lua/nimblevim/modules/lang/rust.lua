-- rust-analyzer and rustfmt come with the Rust toolchain (rustup), not from Mason, so they match the
-- compiler. Without rust-analyzer the server is left out; ftplugin/rust.lua says so once.
return {
  id = "lang.rust",
  name = "Rust",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  plugins = function()
    return {
      {
        "neovim/nvim-lspconfig",
        opts = {
          servers = { rust_analyzer = vim.fn.executable("rust-analyzer") == 1 and {} or false },
        },
      },
      { "stevearc/conform.nvim", optional = true, opts = { formatters_by_ft = { rust = { "rustfmt" } } } },
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "rust", "toml" } } },
    }
  end,
}
