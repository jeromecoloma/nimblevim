return {
  id = "lang.web",
  name = "JS, TS, Vue, Tailwind, CSS, HTML",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  keys = {
    { { "n", "x" }, "<C-e>", desc = "Wrap with an Emmet abbreviation" },
  },
}
