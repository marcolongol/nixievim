vim.api.nvim_create_user_command("WorktreePicker", function()
  require("worktree-picker").open()
end, { desc = "Pick a git worktree" })
