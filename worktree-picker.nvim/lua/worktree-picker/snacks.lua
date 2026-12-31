local core = require("worktree-picker.core")

local M = {}

---@param worktrees worktree-picker.Worktree[]
function M.open(worktrees)
  local items = vim.tbl_map(function(worktree)
    return { text = worktree.name .. " " .. worktree.folder, file = worktree.path, worktree = worktree }
  end, worktrees)

  local picker = require("snacks").picker({
    title = "Worktrees",
    layout = "select",
    finder = function()
      return items
    end,
    format = function(item)
      return core.row(item.worktree, worktrees)
    end,
    confirm = function(self, item)
      self:close()
      if item then
        core.switch(item.worktree, worktrees)
      end
    end,
  })

  core.load_statuses(worktrees, function()
    picker:update({ force = true })
  end)
end

return M
