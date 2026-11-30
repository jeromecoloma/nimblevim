-- With the Flutter SDK on PATH, flutter-tools starts dartls from it and adds the Flutter commands.
-- With only dart on PATH, nvim-lspconfig's dartls. With neither, highlighting only, and
-- ftplugin/dart.lua says so once.
local function has(program)
  return vim.fn.executable(program) == 1
end

-- flutter-tools starts dartls itself, so it gets the capabilities editor.completion gives every server.
local function capabilities(defaults)
  return vim.tbl_deep_extend("force", defaults, (vim.lsp.config["*"] or {}).capabilities or {})
end

-- Switched on live, the Dart files already open have missed the FileType and BufEnter that
-- flutter-tools waits for.
local function setup(plugin, opts)
  require("flutter-tools").setup(opts)
  if plugin.lazy ~= false then
    return
  end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "dart" then
      vim.api.nvim_buf_call(buf, require("flutter-tools.lsp").attach)
      vim.api.nvim_exec_autocmds("BufEnter", { group = "FlutterToolsGroup", buffer = buf })
    end
  end
end

return {
  id = "lang.dart",
  name = "Dart / Flutter",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  plugins = function()
    local flutter = has("flutter")
    local specs = {
      { "neovim/nvim-lspconfig", opts = { servers = { dartls = not flutter and has("dart") and {} or false } } },
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "dart" } } },
    }
    if flutter then
      local spec = {
        "nvim-flutter/flutter-tools.nvim",
        ft = "dart",
        dependencies = { "nvim-lua/plenary.nvim" },
        opts = { lsp = { capabilities = capabilities } },
        config = setup,
      }
      if vim.v.vim_did_enter == 1 then
        spec.lazy = false
      end
      specs[#specs + 1] = spec
    end
    return specs
  end,
}
