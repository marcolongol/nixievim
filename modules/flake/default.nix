{
  imports = [./devshell.nix];
  perSystem = {
    pkgs,
    self',
    ...
  }: {
    formatter = pkgs.alejandra;

    # The names from before packagesDir: `nix run`, CI and the README use
    # them.
    packages = {
      default = self'.packages.nixievim;
      core = self'.packages.nixievim;
      base = self'.packages.nixievim-base;
      neovide = self'.packages.nixievim-neovide;
    };

    checks.worktree-picker-nvim =
      pkgs.runCommand "worktree-picker-nvim-tests" {
        nativeBuildInputs = [pkgs.git pkgs.neovim-unwrapped];
        env = {
          GIT_AUTHOR_NAME = "test";
          GIT_AUTHOR_EMAIL = "test@example.com";
          GIT_COMMITTER_NAME = "test";
          GIT_COMMITTER_EMAIL = "test@example.com";
        };
      } ''
        export HOME=$TMPDIR
        cd ${self'.packages.worktree-picker-nvim}/tests
        nvim --clean -l run.lua
        nvim --clean -l pickers.lua ${with pkgs.vimPlugins; toString [snacks-nvim telescope-nvim plenary-nvim]}
        touch $out
      '';
  };
}
