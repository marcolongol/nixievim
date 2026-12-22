{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.programs.nixievim;
  # The packages come from this flake's overlays.packages. Only read when the
  # option isn't set, so say what's missing instead of "attribute missing".
  fromOverlay = name:
    pkgs.${name}
      or (throw "programs.nixievim: pkgs.${name} doesn't exist. Add nixievim's overlays.packages to your overlays, or set the package option yourself.");
in {
  options.programs.nixievim = {
    enable = lib.mkEnableOption "nixievim";
    package = lib.mkOption {
      type = lib.types.package;
      default = fromOverlay "nixievim";
      defaultText = lib.literalExpression "pkgs.nixievim";
      description = "Nixievim package to install.";
    };
    defaultEditor = lib.mkEnableOption "nixievim as $EDITOR";
    neovide = {
      enable = lib.mkEnableOption "neovide frontend for nixievim";
      package = lib.mkOption {
        type = lib.types.package;
        default = fromOverlay "nixievim-neovide";
        defaultText = lib.literalExpression "pkgs.nixievim-neovide";
        description = "Neovide wrapper package to install.";
      };
    };
    ai.apiKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = lib.literalExpression "config.sops.secrets.anthropic-api-key.path";
      description = "File holding the Anthropic API key for minuet ghost-text completion.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [cfg.package] ++ lib.optional cfg.neovide.enable cfg.neovide.package;
    home.sessionVariables = lib.mkMerge [
      (lib.mkIf cfg.defaultEditor {EDITOR = "nvim";})
      (lib.mkIf (cfg.ai.apiKeyFile != null) {NIXIEVIM_ANTHROPIC_KEY_FILE = cfg.ai.apiKeyFile;})
    ];
  };
}
