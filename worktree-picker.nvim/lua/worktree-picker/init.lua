local core = require("worktree-picker.core")

local M = {}

-- In order of preference, with the module that shows it is installed
local pickers = {
  { name = "snacks", module = "snacks" },
  -- Not just "telescope", which loads without its dependency plenary
  { name = "telescope", module = "telescope.pickers" },
}
local chosen

---@param opts? { picker?: "snacks"|"telescope", symbols?: table<string, string> }
function M.setup(opts)
  opts = opts or {}
  chosen = opts.picker
  core.symbols = vim.tbl_extend("force", core.symbols, opts.symbols or {})
end

---@param name? "snacks"|"telescope" instead of the one from setup()
function M.open(name)
  name = name or chosen
  local worktrees = core.list()
  if not worktrees then
    return vim.notify("Not in a git repository", vim.log.levels.WARN)
  end

  local known = false
  for _, picker in ipairs(pickers) do
    if not name or name == picker.name then
      known = true
      if pcall(require, picker.module) then
        return require("worktree-picker." .. picker.name).open(worktrees)
      end
    end
  end
  local message = not known and ('unknown picker "%s", use "snacks" or "telescope"'):format(name)
    or not name and "install snacks.nvim, or telescope.nvim with plenary.nvim"
    or name == "telescope" and "telescope.nvim or its dependency plenary.nvim is not installed"
    or "snacks.nvim is not installed"
  vim.notify("worktree-picker: " .. message, vim.log.levels.ERROR)
end

return M
