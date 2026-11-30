local function run(file)
  return function()
    require("neotest").run.run(file and vim.fn.expand("%") or nil)
  end
end

return {
  id = "tools.test",
  name = "Test runner (Pest)",
  group = "Tools",
  default = false,
  needs = { "editor.syntax" },
  keys = {
    { "n", "<leader>tn", run(false), desc = "Run the nearest test" },
    { "n", "<leader>tf", run(true), desc = "Run this file's tests" },
  },
  plugins = function()
    return {
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "php" } } },
      {
        "nvim-neotest/neotest",
        cmd = "Neotest",
        dependencies = {
          "nvim-neotest/nvim-nio",
          "nvim-lua/plenary.nvim",
          "nvim-treesitter/nvim-treesitter",
          "V13Axel/neotest-pest",
        },
        config = function()
          require("neotest").setup({ adapters = { require("neotest-pest") } })
        end,
      },
    }
  end,
}
