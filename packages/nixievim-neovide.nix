{
  inputs,
  nixievim,
  neovide,
  writeShellScriptBin,
  makeDesktopItem,
  symlinkJoin,
}: let
  nvim = nixievim.extend inputs.self.nixiePlugins.neovide;
  bin = writeShellScriptBin "neovide" ''
    exec ${neovide}/bin/neovide --neovim-bin ${nvim}/bin/nvim "$@"
  '';
  desktopItem = makeDesktopItem {
    name = "neovide";
    desktopName = "Neovide";
    genericName = "Text Editor";
    comment = "No Nonsense Neovim Client in Rust";
    exec = "neovide %F";
    icon = "neovide";
    categories = ["Utility" "TextEditor"];
    terminal = false;
  };
in
  symlinkJoin {
    name = "neovide";
    paths = [bin desktopItem];
  }
