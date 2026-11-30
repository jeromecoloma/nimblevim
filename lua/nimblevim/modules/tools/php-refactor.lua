return {
  id = "tools.php-refactor",
  name = "PHP refactor menu",
  group = "Tools",
  default = true,
  needs = { "lang.php" },
  keys = {
    { "n", "<leader>pm", desc = "PHP refactor menu" },
    { "n", "<leader>pn", desc = "PHP new class" },
  },
}
