-- :Telescope worktree_picker
return require("telescope").register_extension({
  exports = {
    worktree_picker = function()
      require("worktree-picker").open("telescope")
    end,
  },
})
