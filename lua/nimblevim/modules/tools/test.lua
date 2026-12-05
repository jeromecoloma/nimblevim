local function run(file)
  return function()
    require("neotest").run.run(file and vim.fn.expand("%") or nil)
  end
end

local function sidebar()
  require("neotest")
  require("nimblevim.ui.tests").toggle()
end

return {
  id = "tools.test",
  name = "Test runner (cargo, Pest)",
  group = "Tools",
  default = false,
  needs = { "editor.syntax" },
  keys = {
    { "n", "<leader>tn", run(false), desc = "Run the nearest test" },
    { "n", "<leader>tf", run(true), desc = "Run this file's tests" },
    { "n", "<leader>ts", sidebar, desc = "Test sidebar" },
  },
  plugins = function()
    return {
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "rust", "php" } } },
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
          -- Nimble's sidebar and output frame take the place of neotest's summary, its output popup
          -- after a run and its signs. Tests print for the frame's width.
          local tests = require("nimblevim.ui.tests")
          local neotest = require("neotest")
          -- cargo tests come from rustaceanvim, which lang.rust brings.
          local adapters = { require("neotest-pest") }
          if require("nimblevim.modules").running("lang.rust") then
            table.insert(adapters, 1, require("rustaceanvim.neotest"))
          end
          neotest.setup({
            adapters = adapters,
            consumers = { nimble_tests = tests.consumer },
            summary = { enabled = false },
            output = { open_on_run = false },
            status = { signs = false },
            floating = { border = require("nimblevim.ui.frame").border },
            strategies = { integrated = { width = tests.output_columns() } },
          })
          -- :Neotest summary and neotest.summary open the sidebar.
          neotest.summary = tests
        end,
      },
    }
  end,
}
