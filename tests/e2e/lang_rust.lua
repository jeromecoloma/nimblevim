-- lang.rust alone: rust-analyzer from the toolchain attaches in a Cargo project through
-- rustaceanvim, with the Rust keys, rustfmt on <leader>f, highlighting. Needs rust-analyzer and rustfmt on PATH (rustup).
local t = require("e2e.helper")

vim.o.swapfile = false

local messages = {}
local notify = vim.notify
vim.notify = function(msg, ...)
  messages[#messages + 1] = msg
  return notify(msg, ...)
end

local function lines(buf)
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

for _, program in ipairs({ "rust-analyzer", "rustfmt", "cargo" }) do
  t.check(program .. " is on PATH", vim.fn.executable(program) == 1)
end
t.check("lazy.nvim installed everything", t.wait_lazy(300000))
-- Parser and queries: a file opened between the two gets no highlighting until a restart.
t.check(
  "the rust and toml parsers and queries are installed",
  t.wait(300000, function()
    local ts = require("nvim-treesitter")
    return vim.iter({ "rust", "toml" }):all(function(lang)
      return vim.list_contains(ts.get_installed("parsers"), lang)
        and vim.list_contains(ts.get_installed("queries"), lang)
    end)
  end, 500)
)

local dir = vim.fn.stdpath("cache") .. "/lang-rust"
vim.fn.delete(dir, "rf")
vim.fn.mkdir(dir .. "/src", "p")
vim.fn.writefile({ "[package]", 'name = "sample"', 'version = "0.1.0"', 'edition = "2021"' }, dir .. "/Cargo.toml")
vim.fn.writefile({ "fn main(){", 'println!("hi");}' }, dir .. "/src/main.rs")
vim.cmd.cd(dir)

local buf = t.edit(dir .. "/src/main.rs")
t.check("a .rs file is rust", vim.bo[buf].filetype == "rust")
t.check(
  "Rust highlighting is on",
  t.wait(10000, function()
    return vim.treesitter.highlighter.active[buf] ~= nil
  end)
)
t.check("no message about missing programs", #messages == 0, vim.inspect(messages))

local client
t.check(
  "rust-analyzer attaches",
  t.wait(60000, function()
    client = vim.lsp.get_clients({ bufnr = buf, name = "rust-analyzer" })[1]
    return client and client.initialized
  end)
)
t.check("rustaceanvim starts the only Rust server", #vim.lsp.get_clients({ bufnr = buf }) == 1)
for _, lhs in ipairs({ "<leader>cr", "<leader>ce", "<leader>cm", "<leader>co" }) do
  t.check(lhs .. " is set in the Rust buffer", vim.fn.maparg(lhs, "n", false, true).buffer == 1)
end
t.check("its root is the Cargo.toml folder", client.root_dir == vim.uv.fs_realpath(dir), client.root_dir)

local names = vim.tbl_map(function(f)
  return f.name
end, require("conform").list_formatters_to_run(buf))
t.check("rustfmt is the Rust formatter", vim.deep_equal(names, { "rustfmt" }), vim.inspect(names))
t.keys("<leader>f")
t.check(
  "<leader>f formats with rustfmt",
  t.wait(20000, function()
    return vim.deep_equal(lines(buf), { "fn main() {", '    println!("hi");', "}" })
  end),
  vim.inspect(lines(buf))
)

-- Without the toolchain: no server, and one line said by the Rust ftplugin.
local path = vim.env.PATH
vim.env.PATH = "/usr/bin:/bin"
local spec = require("nimblevim.modules").get("lang.rust").plugins()
t.check(
  "without rust-analyzer the server is left out",
  vim.tbl_get(spec[1], "opts", "servers", "rust_analyzer") == false and vim.g.rustaceanvim.server.auto_attach() == false
)
vim.cmd.source(vim.fs.joinpath(t.repo, "ftplugin/rust.lua"))
vim.env.PATH = path
t.check(
  "it says in one line what is missing",
  #messages == 1
    and messages[1]:find("rust-analyzer and rustfmt not on your PATH", 1, true)
    and not messages[1]:find("\n"),
  vim.inspect(messages)
)
