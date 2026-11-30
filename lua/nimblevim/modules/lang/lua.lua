-- A project with its own .luarc.json keeps its settings. Anywhere else lua_ls reads Lua as Neovim
-- runs it: LuaJIT, modules under lua/, and the vim.* API from $VIMRUNTIME.
local function neovim_lua(client)
  local folder = client.workspace_folders and client.workspace_folders[1]
  if folder and (vim.uv.fs_stat(folder.name .. "/.luarc.json") or vim.uv.fs_stat(folder.name .. "/.luarc.jsonc")) then
    return
  end
  client.config.settings.Lua = vim.tbl_deep_extend("force", client.config.settings.Lua or {}, {
    runtime = { version = "LuaJIT", path = { "lua/?.lua", "lua/?/init.lua" } },
    workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } },
  })
end

return {
  id = "lang.lua",
  name = "Lua",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  tools = { "lua-language-server", "stylua" },
  plugins = function()
    return {
      {
        "neovim/nvim-lspconfig",
        opts = {
          servers = {
            lua_ls = {
              on_init = neovim_lua,
              settings = { Lua = { completion = { callSnippet = "Replace" }, doc = { privateName = { "^_" } } } },
            },
          },
        },
      },
      { "stevearc/conform.nvim", optional = true, opts = { formatters_by_ft = { lua = { "stylua" } } } },
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "lua", "luadoc", "luap" } } },
    }
  end,
}
