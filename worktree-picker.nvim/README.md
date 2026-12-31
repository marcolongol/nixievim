# worktree-picker.nvim

Switch between git worktrees from Neovim. The picker shows what is pending in each
one, and your open files follow the switch.

```
╭────────────────────────────────── Worktrees ───────────────────────────────────╮
│                                                                            4/4 │
│────────────────────────────────────────────────────────────────────────────────│
│ ● trunk          myproject  ✓                                                  │
│   fix/crash      crash      +1 !1 ?2 ✘1                                        │
│   docs/readme    docs       !1                                                 │
│   feature/login  login      ⇡2                                                 │
╰────────────────────────────────────────────────────────────────────────────────╯
```

Each row has the branch (or the commit, when detached), the folder and the git status.
Type to filter, `Enter` switches; the other keys are those of snacks or Telescope. The
rows show at once and the statuses fill in as git answers.

| Symbol | Meaning |
| --- | --- |
| `●` | the worktree you are in |
| `✓` | nothing pending |
| `+` | staged files |
| `!` | modified files, not staged |
| `?` | untracked files |
| `✘` | deleted files |
| `»` | renamed files |
| `󰞇` | conflicted files (needs a [Nerd Font](https://www.nerdfonts.com)) |
| `⇡` `⇣` | commits ahead of and behind the upstream branch |

## Requirements

- Neovim 0.11 or newer
- git 2.31 or newer
- [snacks.nvim](https://github.com/folke/snacks.nvim), or
  [telescope.nvim](https://github.com/nvim-telescope/telescope.nvim) with
  [plenary.nvim](https://github.com/nvim-lua/plenary.nvim)

## Install

The plugin lives in the [nixievim](https://github.com/marcolongol/nixievim) flake for now,
so installing it takes Nix. Add the flake to your inputs:

```nix
inputs.nixievim.url = "github:marcolongol/nixievim";
```

The examples are Home Manager modules and need `inputs` in `extraSpecialArgs`.

### nixvim

```nix
{ inputs, pkgs, ... }: {
  programs.nixvim = {
    enable = true;
    plugins.snacks.enable = true; # or plugins.telescope.enable
    extraPlugins = [
      inputs.nixievim.packages.${pkgs.stdenv.hostPlatform.system}.worktree-picker-nvim
    ];
    keymaps = [
      {
        mode = "n";
        key = "<leader>gw";
        action = "<cmd>WorktreePicker<cr>";
        options.desc = "Worktrees";
      }
    ];
  };
}
```

### Home Manager's Neovim

```nix
{ inputs, pkgs, ... }: {
  programs.neovim = {
    enable = true;
    plugins = [
      pkgs.vimPlugins.snacks-nvim # or telescope-nvim and plenary-nvim
      {
        plugin = inputs.nixievim.packages.${pkgs.stdenv.hostPlatform.system}.worktree-picker-nvim;
        type = "lua";
        config = ''
          vim.keymap.set("n", "<leader>gw", "<cmd>WorktreePicker<cr>", { desc = "Worktrees" })
        '';
      }
    ];
  };
}
```

### Any other Neovim

With snacks or Telescope already installed, build the plugin into Neovim's package folder.
Run it again to update.

```bash
mkdir -p ~/.local/share/nvim/site/pack/nix/start
nix build --refresh "github:marcolongol/nixievim#worktree-picker-nvim" \
  -o ~/.local/share/nvim/site/pack/nix/start/worktree-picker.nvim
```

## Use

`:WorktreePicker` opens the picker. There is no default keymap:

```lua
vim.keymap.set("n", "<leader>gw", "<cmd>WorktreePicker<cr>", { desc = "Worktrees" })
```

`:Telescope worktree_picker` works too, and always uses Telescope.

## Options

`setup()` is only needed to change something. These are the defaults:

```lua
require("worktree-picker").setup({
  picker = nil, -- "snacks" or "telescope"; nil uses snacks if installed, otherwise Telescope
  symbols = {
    current = "●",
    clean = "✓",
    staged = "+",
    modified = "!",
    untracked = "?",
    deleted = "✘",
    renamed = "»",
    conflicted = "󰞇",
    ahead = "⇡",
    behind = "⇣",
  },
})
```

Set only the symbols you want to change.

## Open files

A switch changes Neovim's working directory and replaces each open file with the same
file in the new worktree, in the same window and at the same position. Files that are
open but not visible move too.

These stay as they are:

- files with unsaved changes, or deleted from disk while open; the message after the
  switch says how many
- files that don't exist in the new worktree
- files that fail to open there, for example because of a swap file; the message names them
  and shows the error
- files outside the repository's worktrees
- windows showing a diff, or with `winfixbuf` set

A replaced file loses its undo history unless `undofile` is on. Files that weren't visible
start at the top.

## License

MIT, see [LICENSE](LICENSE).
