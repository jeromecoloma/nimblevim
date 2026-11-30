return {
  id = "editor.editing",
  name = "Comment, surround, pairs, split/join",
  group = "Editor",
  default = true,
  keys = {
    { { "n", "x" }, "<C-/><C-/>", desc = "Comment the line" },
    { { "n", "x" }, "<C-_><C-_>", desc = "Comment the line (Ctrl-/ sent as <C-_>)" },
    { "n", "<C-/>s", desc = "Comment the sentence" },
    { "n", "<C-_>s", desc = "Comment the sentence (Ctrl-/ sent as <C-_>)" },
    { "n", "<C-/>f", desc = "Comment the function" },
    { "n", "<C-_>f", desc = "Comment the function (Ctrl-/ sent as <C-_>)" },
    { "n", "gS", desc = "Split or join code" },
  },
}
