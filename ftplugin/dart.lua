if vim.fn.executable("flutter") == 1 or not require("nimblevim.modules").running("lang.dart") then
  return
end
if vim.fn.executable("dart") == 1 then
  vim.notify_once("Nimble Vim: no Flutter SDK on your PATH, so dartls runs from dart and the Flutter commands are off")
else
  vim.notify_once(
    "Nimble Vim: no Flutter SDK or dart on your PATH, so Dart files get highlighting only",
    vim.log.levels.WARN
  )
end
