-- File types and highlighting for files Neovim leaves without colours: .env files take the bash
-- parser under their own dotenv type, with no shell server or formatter on them; lock files, .http
-- requests and SCSS get their parsers. Every module at its default.
local t = require("e2e.helper")

vim.o.swapfile = false

t.check("lazy.nvim installed everything", t.wait_lazy(300000))
local PARSERS = { "bash", "http", "json", "scss", "toml", "yaml" }
t.check(
  "parsers and queries are installed: " .. table.concat(PARSERS, ", "),
  t.wait(600000, function()
    local ts = require("nvim-treesitter")
    return vim.iter(PARSERS):all(function(lang)
      return vim.list_contains(ts.get_installed("parsers"), lang)
        and vim.list_contains(ts.get_installed("queries"), lang)
    end)
  end, 500)
)

local dir = vim.fn.stdpath("cache") .. "/filetypes"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.cmd.cd(dir)

local ENV = {
  "# Application", -- 1
  'APP_NAME="Tea Shop"',
  "APP_DEBUG=true",
  "export MAIL_FROM=${APP_NAME}@example.test",
  "DB_PASSWORD='s3cret' # trailing", -- 5
}

local function lang(buf)
  local hl = vim.treesitter.highlighter.active[buf]
  return hl and hl.tree:lang()
end

-- Captures at a 1-based line and 0-based column, as "lang:capture".
local function has(buf, row, col, want)
  vim.treesitter.get_parser(buf):parse(true)
  local got = vim.tbl_map(function(c)
    return c.lang .. ":" .. c.capture
  end, vim.treesitter.get_captures_at_pos(buf, row - 1, col))
  t.check(
    ("%s line %d col %d has %s"):format(vim.fs.basename(vim.api.nvim_buf_get_name(buf)), row, col, want),
    vim.list_contains(got, want),
    table.concat(got, " ")
  )
end

local function open(name, content)
  vim.fn.writefile(content or { "x" }, dir .. "/" .. name)
  return t.edit(dir .. "/" .. name)
end

local envs = {}
for _, name in ipairs({ ".env", ".env.production", ".env.local", "app.env" }) do
  local buf = open(name, ENV)
  envs[#envs + 1] = buf
  t.check(name .. " is dotenv", vim.bo[buf].filetype == "dotenv", vim.bo[buf].filetype)
  t.check(
    name .. " is highlighted with the bash parser",
    t.wait(10000, function()
      return lang(buf) == "bash"
    end),
    lang(buf)
  )
end

local env = envs[1]
has(env, 1, 2, "bash:comment")
has(env, 2, 0, "bash:variable")
has(env, 2, 10, "bash:string")
has(env, 4, 0, "bash:keyword.import")
has(env, 4, 17, "bash:punctuation.special")
has(env, 4, 19, "bash:variable")
has(env, 5, 14, "bash:string")
has(env, 5, 23, "bash:comment")
t.check("# comments in .env", vim.bo[env].commentstring:match("^#") ~= nil, vim.bo[env].commentstring)

local sh = open("deploy.sh", { "#!/bin/sh", "echo hi" })
t.check("a .sh file stays sh", vim.bo[sh].filetype == "sh")
t.check(
  "no formatter for .env files (shfmt is for sh)",
  #require("conform").list_formatters_to_run(env) == 0,
  vim.inspect(require("conform").list_formatters_to_run(env))
)
-- Language servers start on FileType; give any a moment to attach.
vim.wait(3000)
for _, buf in ipairs(envs) do
  local names = vim.tbl_map(function(c)
    return c.name
  end, vim.lsp.get_clients({ bufnr = buf }))
  t.check(
    vim.fs.basename(vim.api.nvim_buf_get_name(buf)) .. " has no language server",
    #names == 0,
    table.concat(names, ", ")
  )
end

local function ft(name, want, content)
  local buf = open(name, content)
  t.check(
    ("%s is %s"):format(name, want == "" and "no file type" or want),
    vim.bo[buf].filetype == want,
    vim.bo[buf].filetype
  )
  return buf
end
ft(".envrc", "sh", { "use node" })
ft(".envoy", "")
ft("environment.ts", "typescript", { "export const environment = {}" })

local function highlighted(name, want_ft, want_lang, content)
  local buf = ft(name, want_ft, content)
  t.check(
    name .. " is highlighted with the " .. want_lang .. " parser",
    t.wait(10000, function()
      return lang(buf) == want_lang
    end),
    lang(buf)
  )
  return buf
end
local lock = highlighted("composer.lock", "json", "json", { "{", '  "packages": []', "}" })
has(lock, 2, 3, "json:property")
highlighted("pubspec.lock", "yaml", "yaml", { "packages:", "  args:", '    version: "2.5.0"' })
highlighted("poetry.lock", "toml", "toml", { "[[package]]", 'name = "x"' })
highlighted("app_en.arb", "json", "json", { '{ "hello": "Hello" }' })
local http =
  highlighted("api.http", "http", "http", { "GET http://localhost:8000/api/teas", "Accept: application/json" })
has(http, 1, 0, "http:function.method")
local scss = highlighted("app.scss", "scss", "scss", { "$primary: #336699;", ".card { color: $primary; }" })
has(scss, 2, 1, "scss:type")
