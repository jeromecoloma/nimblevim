return {
  id = "editor.lsp",
  name = "Language servers and tool installer",
  group = "Editor",
  default = true,
  keys = {
    { "n", "gd", desc = "Go to definition" },
    { "n", "<leader>rn", desc = "Rename" },
    { "n", "<leader>lr", desc = "Restart the language server" },
  },
}
