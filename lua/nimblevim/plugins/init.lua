-- lazy.nvim imports this as "nimblevim.plugins", before nimblevim.setup() runs, so pending
-- switch-offs are finished here first and a module switched off last session is not loaded.
local modules = require("nimblevim.modules")
modules.finish_pending()
return { require("nimblevim.theme").spec(), unpack(modules.spec()) }
