return {
  id = "tools.test",
  name = "Test runner (Pest)",
  group = "Tools",
  default = false,
  needs = { "editor.syntax" },
  keys = {
    { "n", "<leader>tn", desc = "Run the nearest test" },
    { "n", "<leader>tf", desc = "Run this file's tests" },
  },
}
