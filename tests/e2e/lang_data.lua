-- lang.data alone: dockerls on a Dockerfile, the compose server only on compose files, yamlls and
-- jsonls with SchemaStore schemas, prettier on <leader>f for JSON and YAML, highlighting.
local t = require("e2e.helper")

vim.o.swapfile = false

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

local function client(buf, name, ms)
  return t.wait(ms or 60000, function()
    local c = vim.lsp.get_clients({ bufnr = buf, name = name })[1]
    return c and c.initialized
  end) and vim.lsp.get_clients({ bufnr = buf, name = name })[1]
end

local function highlighted(buf, lang)
  return t.wait(10000, function()
    local hl = vim.treesitter.highlighter.active[buf]
    return hl and hl.tree:lang() == lang
  end)
end

local function format(buf, want)
  local names = vim.tbl_map(function(f)
    return f.name
  end, require("conform").list_formatters_to_run(buf))
  t.check("prettier formats " .. vim.bo[buf].filetype, vim.deep_equal(names, { "prettier" }), vim.inspect(names))
  t.keys("<leader>f")
  t.check(
    "<leader>f formats " .. vim.bo[buf].filetype .. " with prettier",
    t.wait(20000, function()
      return vim.deep_equal(lines(buf), want)
    end),
    vim.inspect(lines(buf))
  )
end

t.check("lazy.nvim installed everything", t.wait_lazy(300000))
for _, name in ipairs({
  "dockerfile-language-server",
  "docker-compose-language-service",
  "json-lsp",
  "yaml-language-server",
  "prettier",
}) do
  t.check("Mason installed " .. name, t.wait_mason(name, 300000))
end
t.check(
  "the parsers and queries are installed",
  t.wait(300000, function()
    local ts = require("nvim-treesitter")
    return vim.iter({ "dockerfile", "json", "json5", "yaml" }):all(function(lang)
      return vim.list_contains(ts.get_installed("parsers"), lang)
        and vim.list_contains(ts.get_installed("queries"), lang)
    end)
  end, 500)
)

local dir = vim.fn.stdpath("cache") .. "/lang-data"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir, "p")
vim.fn.writefile({}, dir .. "/.git")
vim.fn.writefile({ "FROM alpine:3", 'CMD ["echo", "hi"]' }, dir .. "/Dockerfile")
vim.fn.writefile({ "services:", "  web:", "    image: nginx" }, dir .. "/compose.yaml")
vim.fn.writefile({ "a:   1", "b:", "    - x" }, dir .. "/other.yaml")
vim.fn.writefile({ '{"name":"sample","version":"1.0.0"}' }, dir .. "/package.json")
vim.fn.writefile({ "{", "  // a comment", '  "compilerOptions": {"strict":true}', "}" }, dir .. "/tsconfig.json")
vim.cmd.cd(dir)

local buf = t.edit(dir .. "/Dockerfile")
t.check("a Dockerfile is dockerfile", vim.bo[buf].filetype == "dockerfile")
t.check("Dockerfile highlighting is on", highlighted(buf, "dockerfile"))
t.check("dockerls attaches", client(buf, "dockerls"))

buf = t.edit(dir .. "/compose.yaml")
t.check("compose.yaml is yaml", vim.bo[buf].filetype == "yaml")
t.check("the compose server attaches to compose.yaml", client(buf, "docker_compose_language_service"))
t.check("yamlls attaches to compose.yaml", client(buf, "yamlls"))

buf = t.edit(dir .. "/other.yaml")
t.check("YAML highlighting is on", highlighted(buf, "yaml"))
local yamlls = client(buf, "yamlls")
t.check("yamlls attaches to other YAML files", yamlls)
t.check("the compose server stays off other YAML files", not client(buf, "docker_compose_language_service", 3000))
local yaml_schemas = vim.tbl_get(yamlls.settings, "yaml", "schemas") or {}
t.check(
  "yamlls has the SchemaStore schemas",
  vim.iter(pairs(yaml_schemas)):any(function(url)
    return url:find("github-workflow", 1, true) ~= nil
  end),
  vim.tbl_count(yaml_schemas)
)
format(buf, { "a: 1", "b:", "  - x" })

buf = t.edit(dir .. "/package.json")
t.check("JSON highlighting is on", highlighted(buf, "json"))
local jsonls = client(buf, "jsonls")
t.check("jsonls attaches", jsonls)
t.check(
  "jsonls has the SchemaStore schemas",
  vim.iter(vim.tbl_get(jsonls.settings, "json", "schemas") or {}):any(function(s)
    return vim.list_contains(s.fileMatch or {}, "package.json")
  end)
)
format(buf, { "{", '  "name": "sample",', '  "version": "1.0.0"', "}" })

buf = t.edit(dir .. "/tsconfig.json")
t.check("tsconfig.json is jsonc", vim.bo[buf].filetype == "jsonc")
t.check("JSONC highlighting is on, with the json parser", highlighted(buf, "json"))
t.check("jsonls attaches to JSONC", client(buf, "jsonls"))
format(buf, { "{", "  // a comment", '  "compilerOptions": { "strict": true }', "}" })
