local actions = require("telescope.actions")
local action_set = require("telescope.actions.set")
local action_state = require("telescope.actions.state")
local config = require("telescope.config").values
local finders = require("telescope.finders")
local pickers = require("telescope.pickers")
local themes = require("telescope.themes")

local core = require("worktree-picker.core")

local M = {}

--- Draws the rows again in place. A refresh() would run the finder again and lose the selection.
local function redraw(picker)
  if picker.closed or not picker.manager then
    return
  end
  local index = 0
  for entry in picker.manager:iter() do
    index = index + 1
    if index > picker.max_results then
      break
    end
    picker:entry_adder(index, entry)
  end
  picker:set_selection(picker:get_selection_row())
end

---@param worktrees worktree-picker.Worktree[]
function M.open(worktrees)
  local function display(entry)
    local text, highlights = "", {}
    for _, chunk in ipairs(core.row(entry.value, worktrees)) do
      table.insert(highlights, { { #text, #text + #chunk[1] }, chunk[2] })
      text = text .. chunk[1]
    end
    return text, highlights
  end

  local theme = themes.get_dropdown({
    previewer = false,
    layout_config = {
      width = function(_, columns)
        return math.min(columns, 100)
      end,
    },
  })
  local picker = pickers.new(theme, {
    prompt_title = "Worktrees",
    finder = finders.new_table({
      results = worktrees,
      entry_maker = function(worktree)
        return {
          value = worktree,
          ordinal = worktree.name .. " " .. worktree.folder,
          path = worktree.path,
          display = display,
        }
      end,
    }),
    sorter = config.generic_sorter({}),
    attach_mappings = function(prompt)
      -- Not just select_default: the split and tab keys would open the folder
      action_set.select:replace(function()
        local entry = action_state.get_selected_entry()
        actions.close(prompt)
        if entry then
          core.switch(entry.value, worktrees)
        end
      end)
      return true
    end,
  })
  picker:find()

  core.load_statuses(worktrees, function()
    redraw(picker)
  end)
end

return M
