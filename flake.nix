{
  description = "Nixievim, a Nix-based Neovim configuration using nixvim";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";

    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    flake-parts.url = "github:hercules-ci/flake-parts";

    systems.url = "github:nix-systems/default";

    omninix = {
      url = "github:marcolongol/omninix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.systems.follows = "systems";
    };

    claudecode-nvim = {
      url = "github:coder/claudecode.nvim";
      flake = false;
    };

    nvim-sops = {
      url = "github:prismatic-koi/nvim-sops";
      flake = false;
    };

    blood-nix = {
      url = "github:grisetio/blood-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    systems,
    flake-parts,
    omninix,
    ...
  } @ inputs:
    flake-parts.lib.mkFlake {inherit inputs;} {
      systems = import systems;
      imports = [
        omninix.flakeModules.default
        ./modules/flake
      ];

      omninix = {
        packagesDir = ./packages;
        homeModulesDir = ./modules/home;
        allowUnfree = true;
      };

      flake.nixiePlugins = omninix.lib.discover ./plugins;
    };
}
