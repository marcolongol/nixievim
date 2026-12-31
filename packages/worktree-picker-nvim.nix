{vimUtils}:
vimUtils.buildVimPlugin {
  pname = "worktree-picker.nvim";
  version = "0.1.0";
  src = ../worktree-picker.nvim;
  # They need Telescope, which is optional; the flake's check covers them
  nvimSkipModules = ["worktree-picker.telescope" "telescope._extensions.worktree_picker"];
}
