return {
  id = "editor.finder",
  name = "Finder",
  group = "Editor",
  default = true,
  keys = {
    { "n", "<C-p>", desc = "Find a file" },
    { "n", "<leader>F", desc = "Find a file, including ignored ones" },
    { "n", "<leader>g", desc = "Search text in files" },
    { "n", "<leader>b", desc = "List open buffers" },
    { "n", "<leader>h", desc = "Recent files" },
    { "n", "<leader>s", desc = "Symbols in this file" },
    { "n", ",f", desc = "Functions in this file" },
  },
}
