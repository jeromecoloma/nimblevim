return {
  id = "lang.php",
  name = "PHP / Laravel / Blade",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax", "editor.format" },
  settings = {
    php_version = { choices = { "8.2", "8.3", "8.4", "8.5" }, default = "8.4" },
  },
}
