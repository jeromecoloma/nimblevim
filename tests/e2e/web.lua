-- lang.web on small scratch projects: TypeScript and Vue servers, Tailwind only with a Tailwind
-- config, HTML and CSS servers, Emmet wrap on <C-e>, prettier on <leader>f, breadcrumbs in a type.
local t = require("e2e.helper")

vim.o.swapfile = false

local errors = {}
local notify = vim.notify
vim.notify = function(msg, level, ...)
  if level == vim.log.levels.ERROR then
    errors[#errors + 1] = msg
  end
  return notify(msg, level, ...)
end

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

local function client(buf, name)
  local c = vim.lsp.get_clients({ bufnr = buf, name = name })[1]
  return c and c.initialized and c
end

local function attached(buf, name, ms)
  return t.wait(ms or 60000, function()
    return client(buf, name)
  end)
end

t.check("lazy.nvim installed everything", t.wait_lazy(300000))
for _, name in ipairs({
  "vtsls",
  "vue-language-server",
  "tailwindcss-language-server",
  "css-lsp",
  "html-lsp",
  "emmet-language-server",
  "prettier",
}) do
  t.check("Mason installed " .. name, t.wait_mason(name, 300000))
end

local root = vim.fn.stdpath("cache") .. "/web-test"
vim.fn.delete(root, "rf")
local function write(path, content)
  path = vim.fs.joinpath(root, path)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(content, path)
  return path
end

write("app/package.json", { '{ "name": "app", "private": true }' })
write("app/package-lock.json", { '{ "name": "app", "lockfileVersion": 3, "requires": true, "packages": {} }' })
write("app/tsconfig.json", { '{ "compilerOptions": { "strict": true, "module": "esnext", "target": "es2022" } }' })
local util = write("app/src/util.ts", {
  "export function greet(name: string): string {",
  '  return "hi " + name;',
  "}",
})
local main = write("app/src/main.ts", {
  'import { greet } from "./util";',
  "",
  'console.log(greet("x"));',
})
local vue = write("app/src/App.vue", {
  '<script setup lang="ts">',
  'import { greet } from "./util";',
  'const message = greet("vue");',
  "</script>",
  "",
  "<template>",
  "  <p>{{ message }}</p>",
  "</template>",
})
local html = write("app/index.html", { "<p>hello</p>" })
local css = write("app/src/app.css", { "p { color: red; }" })
local ugly = write("app/src/ugly.ts", { "const  x = {a:1,b:'two'}", "export default x" })
write("tw/tailwind.config.js", { "export default { content: ['./*.html'] };" })
write("tw/package.json", { '{ "name": "tw", "private": true }' })
local tw = write("tw/index.html", { '<p class="text-red-500">hi</p>' })

vim.cmd.cd(root .. "/app")

local buf = t.edit(main)
t.check("vtsls attaches to a .ts file", attached(buf, "vtsls"))
vim.api.nvim_win_set_cursor(0, { 3, 14 })
t.check(
  "gd in TypeScript lands in the other file",
  t.wait(30000, function()
    if vim.api.nvim_buf_get_name(0) ~= util then
      t.keys("gd")
      vim.wait(1000, function()
        return vim.api.nvim_buf_get_name(0) == util
      end)
    end
    return vim.api.nvim_buf_get_name(0) == util
  end, 2000),
  vim.api.nvim_buf_get_name(0)
)
t.check("on the definition", vim.api.nvim_win_get_cursor(0)[1] == 1)

buf = t.edit(vue)
t.check("a .vue file is vue", vim.bo[buf].filetype == "vue")
t.check("vue_ls attaches to the Vue file", attached(buf, "vue_ls"))
t.check("vtsls attaches to the Vue file", attached(buf, "vtsls"))
local plugin = vim.tbl_get(client(buf, "vtsls").settings, "vtsls", "tsserver", "globalPlugins", 1)
t.check(
  "the Vue TypeScript plugin comes from Mason's vue-language-server",
  plugin and vim.uv.fs_stat(plugin.location) and plugin.location:find("/mason/packages/vue-language-server/", 1, true),
  vim.inspect(plugin)
)
vim.api.nvim_win_set_cursor(0, { 3, 18 })
t.check(
  "gd in the Vue script lands in the TypeScript file",
  t.wait(30000, function()
    if vim.api.nvim_buf_get_name(0) ~= util then
      t.keys("gd")
      vim.wait(1000, function()
        return vim.api.nvim_buf_get_name(0) == util
      end)
    end
    return vim.api.nvim_buf_get_name(0) == util
  end, 2000),
  vim.api.nvim_buf_get_name(0)
)
buf = t.edit(vue)
vim.api.nvim_win_set_cursor(0, { 7, 9 })
local hover
t.check(
  "hover in the Vue template is answered through vue_ls and vtsls",
  t.wait(30000, function()
    local res = vim.lsp.buf_request_sync(buf, "textDocument/hover", function(c)
      return vim.lsp.util.make_position_params(0, c.offset_encoding)
    end, 5000)
    hover = vim.inspect(res)
    -- The scratch project has no vue package installed, so the type itself is any.
    return hover:find("(property) message", 1, true)
  end, 1000),
  hover
)
t.check("no error messages from the Vue servers", #errors == 0, vim.inspect(errors))

buf = t.edit(html)
t.check("the HTML server attaches", attached(buf, "html"))
t.check("Emmet attaches to HTML", attached(buf, "emmet_language_server"))
t.check("Tailwind stays off without a Tailwind config", not t.wait(5000, function()
  return client(buf, "tailwindcss")
end))
local input, asked = vim.ui.input, nil
vim.ui.input = function(opts, done)
  asked = opts.prompt
  done("div.box")
end
vim.api.nvim_win_set_cursor(0, { 1, 0 })
t.keys("<C-e>")
t.check(
  "<C-e> wraps the line with an Emmet abbreviation",
  t.wait(10000, function()
    return table.concat(lines(buf), "\n"):find('<div class="box">', 1, true) ~= nil
  end),
  vim.inspect(lines(buf))
)
t.check("it asks for the abbreviation", asked == "Abbreviation: ", asked)
t.check(
  "the line is inside it",
  table.concat(lines(buf), "\n"):find("<p>hello</p>", 1, true) ~= nil,
  vim.inspect(lines(buf))
)

local blade = write("app/resources/views/w.blade.php", { "hello" })
buf = t.edit(blade)
t.check("Emmet attaches to Blade", attached(buf, "emmet_language_server"))
t.keys("V<C-e>")
t.check(
  "<C-e> wraps a selection in Blade",
  t.wait(10000, function()
    return table.concat(lines(buf), "\n"):find('<div class="box">', 1, true) ~= nil
  end),
  vim.inspect(lines(buf))
)
local part = write("app/resources/views/part.blade.php", { "one two three" })
buf = t.edit(part)
t.check(
  "Emmet attaches to the second Blade file",
  t.wait(30000, function()
    return client(buf, "emmet_language_server") ~= nil
  end)
)
vim.api.nvim_win_set_cursor(0, { 1, 4 })
t.keys("viw<C-e>")
t.check(
  "<C-e> wraps only the selected word",
  t.wait(10000, function()
    return lines(buf)[1] == 'one <div class="box">two</div> three'
  end),
  vim.inspect(lines(buf))
)
vim.ui.input = input
t.edit(write("notes.txt", { "plain" }))
local notify, said = vim.notify, nil
vim.notify = function(msg)
  said = msg
end
t.keys("<C-e>")
vim.notify = notify
t.check("without Emmet, <C-e> says why", said and said:find("emmet-language-server", 1, true), said)

buf = t.edit(css)
t.check("the CSS server attaches", attached(buf, "cssls"))

buf = t.edit(tw)
t.check("Tailwind attaches where a tailwind.config.js exists", attached(buf, "tailwindcss"))

buf = t.edit(ugly)
local names = vim.tbl_map(function(f)
  return f.name
end, require("conform").list_formatters_to_run(buf))
t.check("prettier formats TypeScript", vim.deep_equal(names, { "prettier" }), vim.inspect(names))
t.keys("<leader>f")
t.check(
  "<leader>f runs prettier",
  t.wait(20000, function()
    return lines(buf)[1] == 'const x = { a: 1, b: "two" };'
  end),
  vim.inspect(lines(buf))
)

-- The breadcrumbs on a member of a TypeScript type name it once: treesitter names the type's body,
-- the member and its name all "name".
local cart = write("app/src/cart.ts", { "export type CartLine = {", "  name: string;", "  price: number;", "};" })
buf = t.edit(cart)
attached(buf, "vtsls")
vim.api.nvim_win_set_cursor(0, { 2, 2 })
vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
local function crumbs()
  return t.winbar().text
end
t.wait(10000, function()
  return crumbs():find("CartLine.*name")
end)
local _, names = crumbs():gsub("name", "")
t.check("type CartLine › name, the member once", crumbs():find("type CartLine", 1, true) and names == 1, crumbs())
