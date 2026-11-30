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
          -- neotest finds tests in a child nvim, and neotest-pest names them by their path from the
          -- child's working folder. The child follows each :cd here, before neotest looks again.
          vim.api.nvim_create_autocmd("DirChanged", {
            group = vim.api.nvim_create_augroup("nimblevim_neotest_cwd", { clear = true }),
            callback = function()
              local lib = require("neotest.lib")
              local dir = vim.v.event.cwd
              if vim.v.event.scope ~= "window" and dir and lib.subprocess.enabled() then
                require("nio").run(function()
                  lib.subprocess.request("nvim_set_current_dir", dir)
                end)
              end
            end,
          })
          require("neotest").setup({ adapters = { require("neotest-pest") } })
        end,
      },
    }
  end,
}
