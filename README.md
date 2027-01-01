<p align="center">
  <img src="assets/nixievim-banner.png" alt="nixievim">
</p>

# Nixievim

[![CI](https://img.shields.io/github/actions/workflow/status/marcolongol/nixievim/ci.yaml?branch=main&label=CI&style=flat-square)](https://github.com/marcolongol/nixievim/actions/workflows/ci.yaml?query=branch%3Amain)
[![License](https://img.shields.io/github/license/marcolongol/nixievim?style=flat-square)](LICENSE)
[![Renovate](https://img.shields.io/badge/renovate-enabled-brightgreen?logo=renovatebot&style=flat-square)](https://github.com/marcolongol/nixievim/issues/11)
<br>
[![Built with Nix](https://img.shields.io/badge/built%20with-Nix-5277C3?logo=nixos&logoColor=white&style=flat-square)](https://nixos.org)
[![nixpkgs](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmarcolongol%2Fnixievim%2Fmain%2Fflake.lock&query=%24.nodes.nixpkgs.original.ref&label=nixpkgs&logo=nixos&logoColor=white&color=5277C3&style=flat-square)](flake.nix)

> My personal Neovim configuration built with [nixvim](https://github.com/nix-community/nixvim)

A modular, reproducible Neovim setup featuring AI integration, modern completion, and comprehensive language support.

## Quick Start

```bash
# Try instantly (no install required)
nix run "github:marcolongol/nixievim"           # Full configuration
nix run "github:marcolongol/nixievim#base"      # Minimal setup
nix run "github:marcolongol/nixievim#neovide"   # Neovide GUI wrapper
```

## Installation

```nix
# flake.nix
{
  inputs.nixievim.url = "github:marcolongol/nixievim";
}
```

### Home Manager Module (recommended)

```nix
{ inputs, ... }: {
  imports = [ inputs.nixievim.homeModules.default ];

  # The module takes its packages from the overlay. Set these where your
  # nixpkgs is configured (on the NixOS side with `useGlobalPkgs`).
  nixpkgs.overlays = [ inputs.nixievim.overlays.packages ];
  nixpkgs.config.allowUnfree = true; # git-conflict.nvim is unfree

  programs.nixievim = {
    enable = true;
    defaultEditor = true;   # sets $EDITOR to nvim
    neovide.enable = true;  # Neovide GUI wrapper + .desktop entry
  };
}
```

| Option | Default | Description |
| --- | --- | --- |
| `programs.nixievim.enable` | `false` | Install nixievim |
| `programs.nixievim.package` | `pkgs.nixievim` | Nixievim package to install (e.g. `pkgs.nixievim-base`) |
| `programs.nixievim.defaultEditor` | `false` | Set `$EDITOR` to `nvim` |
| `programs.nixievim.neovide.enable` | `false` | Install the Neovide wrapper |
| `programs.nixievim.neovide.package` | `pkgs.nixievim-neovide` | Neovide wrapper package to install |
| `programs.nixievim.ai.apiKeyFile` | `null` | File with an Anthropic API key for ghost-text completion (minuet). Falls back to `$ANTHROPIC_API_KEY`; without either, completion is manual-only |

The overlay builds nixievim on your nixpkgs. This flake tracks `nixos-unstable`, so on a stable nixpkgs it may not evaluate. Set the two `package` options to this flake's own builds instead (`inputs.nixievim.packages.${system}.default` and `.neovide`), and the overlay isn't needed.

In an [OmniNix](https://github.com/marcolongol/omninix) fleet:

```nix
omninix = {
  extraHomeModules.nixievim = inputs.nixievim.homeModules.default;
  extraOverlays.nixievim = inputs.nixievim.overlays.packages;
  allowUnfree = true;
};
```

### As a Package

```nix
# Home Manager
home.packages = [ inputs.nixievim.packages.${pkgs.stdenv.hostPlatform.system}.default ];

# NixOS
environment.systemPackages = [ inputs.nixievim.packages.${pkgs.stdenv.hostPlatform.system}.default ];

# With Neovide GUI
home.packages = [ inputs.nixievim.packages.${pkgs.stdenv.hostPlatform.system}.neovide ];
```

Runtime tools (`ripgrep`, `fd`, `gcc`) are bundled on the wrapper's `PATH`, so you don't need to install them separately.

### Individual Modules

```nix
# Import specific plugins into your nixvim config
programs.nixvim = {
  enable = true;
  imports = [ inputs.nixievim.nixiePlugins.ai ];
};
```

## Configuration Variants

**Base**: Essential plugins (neo-tree, treesitter, git, bufferline)
**Core**: Full setup with AI tools, LSP, snacks.picker, completion, language support
**Neovide**: Core wrapped for the [Neovide](https://neovide.dev) GUI — includes transparency, animations, font config, and a `.desktop` entry for launcher integration

## Features

- **AI Integration**: Claude Code, GitHub Copilot
- **Language Support**: Nix, Python, Lua, Markdown, Web Development, Blood
- **Modern UI**: Dashboard, snacks.picker, neo-tree, bufferline
- **Smart Completion**: blink-cmp with multiple sources
- **Git Integration**: Built-in git workflow tools, worktree picker with git status (`<leader>gw`), also usable on its own as [worktree-picker.nvim](worktree-picker.nvim); quitting lazygit (`<leader>gg`) with `q` in another worktree switches too

## Available Modules

**Core**: `common`, `neo-tree`, `snacks`, `treesitter`, `git`, `bufferline`
**Languages**: `lang.nix`, `lang.python`, `lang.lua`, `lang.md`, `lang.webdev`, `lang.blood`
**Tools**: `ai`, `lsp`, `blink-cmp`, `firenvim`, `ux`, `neovide`

## Requirements

- [Nix](https://nixos.org/download.html) with flakes enabled

## License

MIT License - see [LICENSE](LICENSE) file.

## Acknowledgments

Built with [nixvim](https://github.com/nix-community/nixvim) • Inspired by [nvix](https://github.com/niksingh710/nvix)
