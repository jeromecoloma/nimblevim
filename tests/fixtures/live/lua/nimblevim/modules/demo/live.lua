return {
  id = "demo.live",
  name = "Live switch-on demo",
  group = "Demo",
  default = false,
  needs = { "demo.helper" },
  keys = {
    { "n", "<leader>zl", "<cmd>NimbleLiveDemo<cr>", desc = "Run the live demo command" },
  },
  plugins = function()
    local fixtures = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h:h:h:h")
    return {
      { dir = fixtures .. "/live-plugin", name = "nimblevim-live" },
    }
  end,
}
