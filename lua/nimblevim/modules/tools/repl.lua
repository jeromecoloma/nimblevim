return {
  id = "tools.repl",
  name = "Python REPL",
  group = "Tools",
  default = false,
  keys = {
    { "n", "<leader>rr", desc = "REPL: show or hide" },
    { "n", "<leader>rR", desc = "REPL: restart" },
    { "n", "<leader>rs", desc = "REPL: start" },
    { "n", "<leader>rl", desc = "REPL: send line" },
    { "n", "<leader>rf", desc = "REPL: send file" },
    { { "n", "x" }, "<leader>rc", desc = "REPL: send selection" },
    { "n", "<leader>rp", desc = "REPL: send paragraph" },
    { "n", "<leader>rb", desc = "REPL: send block" },
    { "n", "<leader>rj", desc = "REPL: send block and move on" },
    { "n", "<leader>rx", desc = "REPL: clear" },
  },
}
