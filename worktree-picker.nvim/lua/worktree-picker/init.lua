local core = require("worktree-picker.core")

local M = {}

---@param opts? { symbols?: table<string, string> }
function M.setup(opts)
  core.symbols = vim.tbl_extend("force", core.symbols, opts and opts.symbols or {})
end

function M.open()
  local worktrees = core.list()
  if not worktrees then
    return vim.notify("Not in a git repository", vim.log.levels.WARN)
  end
  require("worktree-picker.snacks").open(worktrees)
end

return M
