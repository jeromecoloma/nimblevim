if not require("nimblevim.modules").running("lang.rust") then
  return
end
local missing = vim.tbl_filter(function(program)
  return vim.fn.executable(program) == 0
end, { "rust-analyzer", "rustfmt" })
if #missing > 0 then
  vim.notify_once(
    ("Nimble Vim: %s not on your PATH; install with rustup component add %s"):format(
      table.concat(missing, " and "),
      table.concat(missing, " ")
    ),
    vim.log.levels.WARN
  )
end
