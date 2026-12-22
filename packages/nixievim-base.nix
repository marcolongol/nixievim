{
  inputs,
  pkgs,
}:
inputs.nixvim.legacyPackages.${pkgs.stdenv.hostPlatform.system}.makeNixvimWithModule {
  inherit pkgs;
  extraSpecialArgs = {
    inherit inputs;
    inherit (inputs) self;
  };
  # A list, here and in `extend`: wrapping the modules in `imports` changes
  # the order plugins load in.
  module = with inputs.self.nixiePlugins; [common neo-tree bufferline treesitter git ux snacks];
}
