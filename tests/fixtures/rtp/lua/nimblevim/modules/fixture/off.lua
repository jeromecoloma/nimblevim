return {
  id = "fixture.off",
  name = "Off by default",
  group = "Fixture",
  default = false,
  settings = {
    size = { choices = { "s", "m", "l" }, default = "s" },
  },
  keys = {
    { "n", "<leader>zf", "<cmd>echo 'fixture'<cr>", desc = "Fixture key" },
  },
  plugins = function(settings)
    local fixtures = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h:h:h:h")
    return {
      { dir = fixtures .. "/plugin", name = "nimblevim-fixture", opts = { size = settings.size } },
    }
  end,
}
