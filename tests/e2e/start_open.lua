-- Opening a file from the start screen lands in Normal mode: through the finder (f, Ctrl-p, the
-- text search) and a recent file's number, and through the finder again from a file already open.
-- The finder's prompt is in Insert mode; the first file opened loads plugins that look at every
-- buffer, the prompt's too (ui.colorizer does), and that used to bring Insert mode back in the
-- file. A BufReadPre hook does the same here on every open, as such a plugin does once.
local t = require("e2e.helper")

t.check("lazy.nvim has nothing left to install", t.wait_lazy(300000))
t.wait(2000, function()
  return vim.bo.filetype == "nimblestart"
end)
t.check("nvim with no file starts on the start screen", vim.bo.filetype == "nimblestart", vim.bo.filetype)

local root = vim.fs.joinpath(vim.fn.stdpath("cache"), "start-open")
vim.fn.delete(root, "rf")
local files = { "app/CartService.php", "app/Product.php", "README.md" }
for _, f in ipairs(files) do
  vim.fn.mkdir(vim.fs.dirname(root .. "/" .. f), "p")
end
vim.fn.writefile({ "<?php", "", "class CartService {}" }, root .. "/app/CartService.php")
vim.fn.writefile({ "<?php", "", "class Product {}" }, root .. "/app/Product.php")
vim.fn.writefile({ "# Shop", "", "needle_7316 in the readme" }, root .. "/README.md")
vim.fn.chdir(root)
vim.o.columns, vim.o.lines = 150, 42

vim.api.nvim_create_autocmd("BufReadPre", {
  callback = function()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(buf) then
        local _ = vim.bo[buf].buftype
      end
    end
  end,
})

local function prompt_buf()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "TelescopePrompt" then
      return buf
    end
  end
end

local function current()
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":.")
end

-- Presses keys that open the finder, types text in its prompt, waits for want among the results,
-- presses Enter: as a real UI does, Insert mode stays until something ends it (feedkeys "x!").
-- Returns the mode once the file is open: "n" when Insert mode ended by itself, else the mode it
-- was left in (Esc then ends it), or nil and why when a step did not happen.
local function pick(keys, text, want)
  local steps = {
    {
      name = "the finder opens in Insert mode",
      ready = function()
        return prompt_buf() and vim.api.nvim_get_mode().mode == "i"
      end,
      run = function()
        return text
      end,
    },
    {
      name = want .. " is selected",
      ready = function()
        local e = prompt_buf() and require("telescope.actions.state").get_selected_entry()
        return e and (vim.endswith(e.filename or "", want) or vim.endswith(e.value or "", want))
      end,
      run = function()
        return "<CR>"
      end,
    },
  }
  local i, since, failed, left, busy = 1, vim.uv.now(), nil, nil, false
  local function feed(s)
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(s, true, false, true), "m", false)
  end
  local timer = assert(vim.uv.new_timer())
  timer:start(
    100,
    50,
    vim.schedule_wrap(function()
      if busy then
        return
      end
      busy = true
      local step = steps[i]
      if step then
        local ok, ready = pcall(step.ready)
        if ok and ready then
          i, since = i + 1, vim.uv.now()
          feed(step.run())
        elseif vim.uv.now() - since > 10000 then
          failed, i = step.name, #steps + 1
          feed("<Esc><Esc>")
        end
      elseif not left and current() == want and vim.uv.now() - since > 1000 then
        -- The file is open and Insert mode is still on: end it, or this would wait for keys forever.
        left = vim.api.nvim_get_mode().mode
        feed("<Esc>")
      elseif vim.uv.now() - since > 10000 then
        failed = failed or ("%s is not open (%s is)"):format(want, current())
        feed("<Esc>")
      end
      busy = false
    end)
  )
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "mx!", false)
  timer:stop()
  timer:close()
  if failed then
    return nil, failed
  end
  return left or vim.api.nvim_get_mode().mode
end

local function back_to_start()
  vim.cmd("NimbleStart")
  return vim.bo.filetype == "nimblestart"
end

local mode, why = pick("f", "cartserv", "app/CartService.php")
t.check("f, a name and Enter open the file", current() == "app/CartService.php" and why == nil, why or current())
t.check("in Normal mode", mode == "n", mode)

t.check("the start screen again", back_to_start())
mode, why = pick("<C-p>", "product", "app/Product.php")
t.check("Ctrl-p, a name and Enter open the file", current() == "app/Product.php" and why == nil, why or current())
t.check("in Normal mode", mode == "n", mode)

t.check("the start screen again", back_to_start())
mode, why = pick("<leader>g", "needle_7316", "README.md")
t.check("space g, a word and Enter open the file it is in", current() == "README.md" and why == nil, why or current())
t.check("in Normal mode", mode == "n", mode)

vim.v.oldfiles = { root .. "/README.md" }
t.check("the start screen again", back_to_start())
t.keys("1")
t.check("1 opens the newest recent file", current() == "README.md", current())
t.check("in Normal mode", vim.api.nvim_get_mode().mode == "n", vim.api.nvim_get_mode().mode)

vim.cmd("bwipeout! " .. vim.fn.fnameescape(root .. "/app/Product.php"))
mode, why = pick("<C-p>", "product", "app/Product.php")
t.check("from a file, Ctrl-p, a name and Enter open another", current() == "app/Product.php" and why == nil, why or current())
t.check("in Normal mode", mode == "n", mode)
