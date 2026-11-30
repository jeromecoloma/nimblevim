-- Asked by inside.sh through nvim --server ... --remote-expr, in the Nimble Vim running in tmux.
-- Returns one line of text for the shell to read.
return function(what)
  if what == "busy" then
    local pending, failed = {}, {}
    for name, plugin in pairs(require("lazy.core.config").plugins) do
      local tasks = plugin._.tasks or {}
      local running = vim.iter(tasks):any(function(task)
        return task:running()
      end)
      local errors = vim.iter(tasks):any(function(task)
        return task:has_errors()
      end)
      if running or not (plugin._.installed or errors) then
        pending[#pending + 1] = name
      elseif errors then
        failed[#failed + 1] = "failed:" .. name
      end
    end
    for _, row in ipairs(require("nimblevim.health").tools()) do
      if row.status == "installing" then
        pending[#pending + 1] = row.tool
      end
    end
    local ts = require("lazy.core.config").plugins["nvim-treesitter"]
    if ts and ts._.loaded then
      local have = require("nvim-treesitter").get_installed()
      for _, lang in ipairs(require("lazy.core.plugin").values(ts, "opts", false).ensure_installed or {}) do
        if not vim.list_contains(have, lang) then
          pending[#pending + 1] = "parser:" .. lang
        end
      end
    end
    table.sort(pending)
    table.sort(failed)
    if #pending == 0 then
      return vim.trim("idle " .. table.concat(failed, " "))
    end
    return table.concat(pending, " ")
  elseif what == "health" then
    local health = require("nimblevim.health")
    local out = {}
    for _, row in ipairs(vim.list_extend(health.tools(), health.programs_check())) do
      out[#out + 1] = ("%s %s %s"):format(row.level, row.name, row.status or "")
    end
    return table.concat(out, "\n")
  elseif what == "start" then
    return vim.bo.filetype
  elseif what == "php" then
    local buf = vim.api.nvim_get_current_buf()
    local clients = vim.tbl_map(function(c)
      return c.name
    end, vim.lsp.get_clients({ bufnr = buf }))
    local hl = vim.treesitter.highlighter.active[buf] ~= nil
    return ("%s ts=%s lsp=%s"):format(vim.bo.filetype, hl and "on" or "off", table.concat(clients, ","))
  elseif what == "messages" then
    return vim.fn.execute("messages")
  end
  return "unknown probe " .. tostring(what)
end
