local PRETTIER =
  { "css", "html", "javascript", "javascriptreact", "less", "scss", "typescript", "typescriptreact", "vue" }

-- lspconfig's root files for Tailwind, without its fallback to any .git folder.
local TAILWIND_FILES = { "tailwind.config.js", "tailwind.config.cjs", "tailwind.config.mjs", "tailwind.config.ts" }

local function mason_path(...)
  return vim.fs.joinpath(vim.env.MASON or vim.fs.joinpath(vim.fn.stdpath("data"), "mason"), ...)
end

-- The Vue TypeScript plugin ships inside Mason's vue-language-server. Resolved when vtsls starts,
-- by then Mason is set up. The plugin table is changed in place, because the client already holds
-- config.settings.
local function vue_plugin(_, config)
  local plugin = vim.tbl_get(config, "settings", "vtsls", "tsserver", "globalPlugins", 1)
  if plugin then
    plugin.location = mason_path("packages", "vue-language-server", "node_modules", "@vue", "language-server")
  end
end

-- Tailwind starts only where a tailwind.config.* or a package.json that names tailwindcss is found.
local function tailwind_root(bufnr, on_dir)
  local name = vim.api.nvim_buf_get_name(bufnr)
  local files = require("lspconfig.util").insert_package_json(vim.deepcopy(TAILWIND_FILES), "tailwindcss", name)
  local found = vim.fs.find(files, { path = name, upward = true })[1]
  if found then
    on_dir(vim.fs.dirname(found))
  end
end

-- Wraps the line, or the selection, in an Emmet abbreviation, expanded by emmet-language-server.
local function wrap()
  local client = vim.lsp.get_clients({ bufnr = 0, name = "emmet_language_server" })[1]
  if not client then
    return vim.notify("Emmet wrap needs emmet-language-server, which is not running here", vim.log.levels.WARN)
  end
  local buf, mode = vim.api.nvim_get_current_buf(), vim.fn.mode()
  local from, to, lines
  if mode == "v" then
    vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
    from, to = vim.api.nvim_buf_get_mark(buf, "<"), vim.api.nvim_buf_get_mark(buf, ">")
    local last = vim.api.nvim_buf_get_lines(buf, to[1] - 1, to[1], false)[1]
    local col = math.min(to[2], math.max(#last - 1, 0))
    to[2] = #last == 0 and 0 or col + vim.str_utf_end(last, col + 1) + 1
    lines = vim.api.nvim_buf_get_text(buf, from[1] - 1, from[2], to[1] - 1, to[2], {})
  else
    if mode == "V" or mode == "\22" then
      vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
      from, to = vim.api.nvim_buf_get_mark(buf, "<")[1], vim.api.nvim_buf_get_mark(buf, ">")[1]
    else
      from = vim.api.nvim_win_get_cursor(0)[1]
      to = from
    end
    lines = vim.api.nvim_buf_get_lines(buf, from - 1, to, false)
  end
  vim.ui.input({ prompt = "Abbreviation: " }, function(abbreviation)
    if not abbreviation or abbreviation == "" then
      return
    end
    local params = {
      abbreviation = abbreviation,
      language = vim.bo[buf].filetype,
      options = { text = vim.trim(table.concat(lines, "\n")) },
    }
    client:request("emmet/expandAbbreviation", params, function(err, result)
      if err or type(result) ~= "string" or not vim.api.nvim_buf_is_valid(buf) then
        return
      end
      local out = vim.split(result, "\n")
      if type(from) == "table" then
        vim.api.nvim_buf_set_text(buf, from[1] - 1, from[2], to[1] - 1, to[2], out)
      else
        vim.api.nvim_buf_set_lines(buf, from - 1, to, false, out)
      end
    end, buf)
  end)
end

local function prettier()
  local out = {}
  for _, ft in ipairs(PRETTIER) do
    out[ft] = { "prettier" }
  end
  return out
end

return {
  id = "lang.web",
  name = "JS, TS, Vue, Tailwind, CSS, HTML",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  tools = {
    "vtsls",
    "vue-language-server",
    "tailwindcss-language-server",
    "css-lsp",
    "html-lsp",
    "emmet-language-server",
    "prettier",
  },
  keys = {
    { { "n", "x" }, "<C-e>", wrap, desc = "Wrap with an Emmet abbreviation" },
  },
  plugins = function()
    return {
      {
        "neovim/nvim-lspconfig",
        opts = {
          servers = {
            vtsls = {
              filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact", "vue" },
              before_init = vue_plugin,
              settings = {
                vtsls = {
                  tsserver = {
                    globalPlugins = {
                      {
                        name = "@vue/typescript-plugin",
                        languages = { "vue" },
                        configNamespace = "typescript",
                        enableForWorkspaceTypeScriptVersions = true,
                      },
                    },
                  },
                },
              },
            },
            vue_ls = {},
            tailwindcss = { root_dir = tailwind_root },
            cssls = {},
            html = {},
            emmet_language_server = {
              filetypes = {
                "astro",
                "blade",
                "css",
                "eruby",
                "html",
                "htmlangular",
                "htmldjango",
                "javascript",
                "javascriptreact",
                "less",
                "pug",
                "sass",
                "scss",
                "svelte",
                "typescriptreact",
                "vue",
              },
            },
          },
        },
      },
      { "stevearc/conform.nvim", optional = true, opts = { formatters_by_ft = prettier() } },
      {
        "nvim-treesitter/nvim-treesitter",
        opts = { ensure_installed = { "css", "html", "http", "javascript", "scss", "tsx", "typescript", "vue" } },
      },
    }
  end,
}
