-- File names Neovim gives no file type, or one that colours them poorly.
local M = {}

function M.setup()
  vim.filetype.add({
    extension = {
      env = "dotenv",
      arb = "json", -- Flutter's translation files
      ["code-workspace"] = "jsonc",
    },
    filename = {
      [".env"] = "dotenv",
      [".flaskenv"] = "dotenv",
      ["composer.lock"] = "json",
      ["pubspec.lock"] = "yaml",
      ["poetry.lock"] = "toml",
      [".flake8"] = "dosini",
      [".eslintignore"] = "gitignore",
      [".stylelintignore"] = "gitignore",
    },
    pattern = {
      -- .env.local, .env.production, ...; after extensions, so .env.json stays JSON.
      ["%.env%.[%w_.-]+"] = { "dotenv", { priority = -1 } },
      -- VS Code's settings, tasks and launch files allow comments.
      [".*/%.vscode/[^/]+%.json"] = "jsonc",
    },
  })
  -- KEY=value lines read as shell assignments. dotenv is its own file type, so no shell server,
  -- linter or formatter treats a .env file as a script.
  vim.treesitter.language.register("bash", "dotenv")
end

return M
