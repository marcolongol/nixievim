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
  };
}
