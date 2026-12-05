-- rust-analyzer and rustfmt come with the Rust toolchain (rustup), not from Mason, so they match the
-- compiler. rustaceanvim starts rust-analyzer, so lspconfig does not. Without rust-analyzer the
-- server is left out; ftplugin/rust.lua says so once.
local function border()
  return require("nimblevim.ui.frame").border
end

-- rustaceanvim reads vim.g.rustaceanvim when it first starts a server, so it is set before then.
-- rust-analyzer checks each save with clippy when cargo has it, else with cargo check.
local function rustaceanvim_config(set_rust_keys)
  vim.g.rustaceanvim = {
    tools = { float_win_config = { border = border() } },
    server = {
      auto_attach = function()
        return vim.fn.executable("rust-analyzer") == 1
      end,
      on_attach = function(_, buf)
        set_rust_keys(buf)
      end,
      default_settings = {
        ["rust-analyzer"] = {
          checkOnSave = true,
          check = vim.fn.executable("cargo-clippy") == 1 and { command = "clippy" } or nil,
        },
      },
    },
  }
end

local function rust_lsp(...)
  local args = { ... }
  return function()
    vim.cmd.RustLsp(args)
  end
end

local function crates(fn)
  return function()
    require("crates")[fn]()
  end
end

-- Buffer-local: set in each Rust buffer rust-analyzer attaches to, and in Cargo.toml.
local RUST_KEYS = {
  { "<leader>cr", rust_lsp("runnables"), "Rust runnables: pick and run a cargo target or test" },
  { "<leader>ce", rust_lsp("explainError"), "Explain the error under the cursor (rustc --explain)" },
  { "<leader>cm", rust_lsp("expandMacro"), "Expand the macro under the cursor" },
  { "<leader>co", rust_lsp("openCargo"), "Open Cargo.toml" },
}
local CARGO_KEYS = {
  { "<leader>cu", crates("update_crate"), "Update the crate under the cursor (Cargo.toml)" },
  { "<leader>ci", crates("show_popup"), "Crate versions and features (Cargo.toml)" },
}

local function set_keys(buf, list)
  for _, key in ipairs(list) do
    vim.keymap.set("n", key[1], key[2], { buffer = buf, desc = key[3] })
  end
end

local function cargo_toml(buf)
  return vim.fs.basename(vim.api.nvim_buf_get_name(buf)) == "Cargo.toml"
end

-- The registry lists them for the panel and the docs, under the plugin each calls; they are set per
-- buffer, not by keys.apply.
local function listed(list, plugin)
  return vim.tbl_map(function(key)
    return { "n", key[1], desc = key[3], builtin = plugin }
  end, list)
end

return {
  id = "lang.rust",
  name = "Rust",
  group = "Languages",
  default = true,
  needs = { "editor.lsp", "editor.syntax" },
  keys = vim.list_extend(listed(RUST_KEYS, "rustaceanvim"), listed(CARGO_KEYS, "crates.nvim")),
  plugins = function()
    rustaceanvim_config(function(buf)
      set_keys(buf, RUST_KEYS)
    end)
    return {
      { "neovim/nvim-lspconfig", opts = { servers = { rust_analyzer = false } } },
      { "stevearc/conform.nvim", optional = true, opts = { formatters_by_ft = { rust = { "rustfmt" } } } },
      { "nvim-treesitter/nvim-treesitter", opts = { ensure_installed = { "rust", "toml" } } },
      -- rustaceanvim is a filetype plugin that starts rust-analyzer in Rust buffers, so lazy.nvim must
      -- not load it lazily. Switched on live, the Rust buffers already open get it here.
      {
        "mrcjkb/rustaceanvim",
        version = "^7",
        lazy = false,
        config = function(plugin)
          if vim.v.vim_did_enter == 0 then
            return
          end
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "rust" then
              vim.api.nvim_buf_call(buf, function()
                vim.cmd.source(vim.fs.joinpath(plugin.dir, "ftplugin", "rust.lua"))
              end)
            end
          end
        end,
      },
      {
        "saecki/crates.nvim",
        tag = "stable",
        event = { "BufRead Cargo.toml", "BufNewFile Cargo.toml" },
        -- crates.nvim's own language server gives completion, hover and code actions in Cargo.toml.
        opts = {
          popup = { border = border() },
          lsp = { enabled = true, actions = true, completion = true, hover = true },
        },
        config = function(_, opts)
          require("crates").setup(opts)
          vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
            group = vim.api.nvim_create_augroup("nimblevim_crates_keys", { clear = true }),
            pattern = "Cargo.toml",
            callback = function(ev)
              set_keys(ev.buf, CARGO_KEYS)
            end,
          })
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            if cargo_toml(buf) then
              set_keys(buf, CARGO_KEYS)
            end
          end
        end,
      },
    }
  end,
}
