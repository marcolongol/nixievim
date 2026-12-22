{
  inputs,
  nixievim-base,
}:
nixievim-base.extend (with inputs.self.nixiePlugins; [firenvim ai blink-cmp lsp lang sops])
