-- Run with: make test
-- config/filetypes.lua: .env files get the dotenv file type and the bash parser's colours; names
-- that only look like one keep their own; lock and other files Neovim leaves without a type get one.
vim.opt.rtp:prepend(vim.fn.getcwd())

local function check(name, ok, detail)
  if not ok then
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    os.exit(1)
  end
  io.stdout:write("ok   " .. name .. "\n")
end

require("nimblevim.config.filetypes").setup()

local function is(path, want)
  local got = vim.filetype.match({ filename = path })
  check(("%s is %s"):format(path, want or "nothing"), got == want, got)
end

for _, name in ipairs({
  ".env",
  ".env.local",
  ".env.production",
  ".env.staging",
  ".env.example",
  ".env.testing",
  ".env.dusk.local",
  ".env.dev_2",
  "app.env",
  ".flaskenv",
}) do
  is(name, "dotenv")
  is("/srv/shop/" .. name, "dotenv")
end

-- Not .env files.
is(".envrc", "sh")
is("environment.ts", "typescript")
is("env.ts", "typescript")
is(".env.json", "json")
is(".env.ts", "typescript")
is(".env.yml", "yaml")
is(".envoy", nil)
is(".environment", nil)
is(".env-cmdrc", nil)
is("dotenv", nil)

is("composer.lock", "json")
is("package-lock.json", "json")
is("pubspec.lock", "yaml")
is("poetry.lock", "toml")
is("Cargo.lock", "toml")
is("app_en.arb", "json")
is("shop.code-workspace", "jsonc")
is("/srv/shop/.vscode/settings.json", "jsonc")
is("/srv/shop/.vscode/extensions.json", "jsonc")
is("/srv/shop/composer.json", "json")
is(".flake8", "dosini")
is(".eslintignore", "gitignore")
is(".stylelintignore", "gitignore")

check("dotenv uses the bash parser", vim.treesitter.language.get_lang("dotenv") == "bash")

-- Without a parser: the shell syntax's colours and # comments.
vim.cmd("filetype plugin on")
vim.cmd("syntax on")
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "# comment", 'APP_NAME="Shop"' }, dir .. "/.env.local")
vim.cmd.edit(dir .. "/.env.local")
check("an opened .env.local is dotenv", vim.bo.filetype == "dotenv", vim.bo.filetype)
check("dotenv syntax is loaded", vim.b.current_syntax == "dotenv", vim.b.current_syntax)
check(
  "dotenv strings take the shell's colours",
  vim.fn.synIDattr(vim.fn.synID(2, 12, 1), "name"):match("^sh") ~= nil,
  vim.fn.synIDattr(vim.fn.synID(2, 12, 1), "name")
)
check("dotenv comments with #", vim.bo.commentstring == "# %s", vim.bo.commentstring)
