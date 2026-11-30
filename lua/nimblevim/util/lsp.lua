-- Language servers on Neovim's own vim.lsp.config / vim.lsp.enable. A module adds one with
-- { "neovim/nvim-lspconfig", opts = { servers = { <name> = <vim.lsp.Config> } } }, which is merged
-- over nvim-lspconfig's lsp/<name>.lua. A server set to false is left out.
local M = {}

local enabled = {}

-- Runs fn(opts) again with the plugin's newly merged opts after lazy.nvim re-reads the spec, as it
-- does when a module is switched on live, once the plugin has loaded. lazy.nvim keeps the merged
-- opts of the old spec in plugin._.cache, so that is cleared first. Checked against lazy.nvim 85c7ff3.
function M.on_spec_change(name, fn)
  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("nimblevim.spec." .. name, { clear = true }),
    pattern = "LazyPlugins",
    callback = function()
      local plugin = require("lazy.core.config").plugins[name]
      if plugin and plugin._.loaded then
        plugin._.cache = nil
        fn(require("lazy.core.plugin").values(plugin, "opts", false))
      end
    end,
  })
end

local function apply(opts)
  if opts.capabilities then
    vim.lsp.config("*", { capabilities = opts.capabilities })
  end
  local new = {}
  for name, cfg in pairs(opts.servers or {}) do
    if type(cfg) == "table" and next(cfg) then
      vim.lsp.config(name, cfg)
    end
    if cfg ~= false and not enabled[name] then
      enabled[name] = true
      new[#new + 1] = name
    end
  end
  if #new > 0 then
    table.sort(new)
    vim.lsp.enable(new)
  end
end

-- Loaded by the BufNewFile of `:edit newfile.php`, vim.lsp.enable() fires FileType in every buffer,
-- and Neovim then skips detecting the new file's filetype. Detect it once that event is done.
local function detect_skipped()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local bo = vim.bo[buf]
    if vim.api.nvim_buf_is_loaded(buf) and bo.buftype == "" and bo.filetype == "" then
      if vim.api.nvim_buf_get_name(buf) ~= "" then
        vim.api.nvim_buf_call(buf, function()
          vim.cmd("filetype detect")
        end)
      end
    end
  end
end

function M.setup(opts)
  vim.diagnostic.config({ float = { source = true } })
  apply(opts)
  M.on_spec_change("nvim-lspconfig", apply)
  if vim.v.vim_did_enter == 1 then
    vim.schedule(detect_skipped)
  end
end

-- Starts the enabled servers on open buffers they were missing from, e.g. once Mason has installed one.
function M.reattach()
  local names = vim.tbl_keys(enabled)
  if #names > 0 then
    vim.lsp.enable(names)
  end
end

-- One definition: jump there. Several: a Telescope list when the finder module is on, else the quickfix list.
function M.definition()
  if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/definition" }) == 0 then
    return vim.cmd("normal! gd")
  end
  local ok, builtin = false, nil
  if require("nimblevim.modules").running("editor.finder") then
    ok, builtin = pcall(require, "telescope.builtin")
  end
  if ok then
    builtin.lsp_definitions()
  else
    vim.lsp.buf.definition()
  end
end

return M
