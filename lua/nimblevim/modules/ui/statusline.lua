-- The status parts of the top bar (lua/nimblevim/ui/bar.lua): the mode, a macro being recorded,
-- this file's errors and warnings, the branch, the changes and the position. No plugin: the bar
-- reads whether this module runs.
return {
  id = "ui.statusline",
  name = "Status line",
  group = "Look",
  default = true,
}
