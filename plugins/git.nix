{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib.nixvim) mkRaw;
  inherit (config.nixievim.mkKey) mkKeymap wKeyObj;
in {
  plugins = {
    git-conflict = {
      enable = true;
      settings.default_mappings = true;
    };
    gitsigns = {
      enable = true;
      settings = {
        current_line_blame = true;
      };
    };
    gitignore = {
      enable = true;
    };
    diffview = {
      enable = true;
      # match neo-tree's default width (40)
      settings.file_panel.win_config.width = 40;
    };
    lazygit = {
      enable = true;
      # Quitting with q in another worktree moves Neovim there
      settings.worktree_switch = 1;
    };
  };

  # Not pkgs.worktree-picker-nvim: this module is also exported on its own, without the overlay
  extraPlugins = [(pkgs.callPackage ../packages/worktree-picker-nvim.nix {})];

  wKeyList = [
    (wKeyObj ["<leader>g" "" "git"])
    (wKeyObj ["<leader>gh" "󰫅" "hunks"])
    (wKeyObj ["<leader>gd" "󰢪" "diffview"])
    (wKeyObj ["<leader>gx" "󰘭" "conflict"])
  ];

  keymaps = [
    (mkKeymap "n" "<leader>ghS" "<cmd>lua require('gitsigns').stage_buffer()<cr>" "Stage Buffer")
    (mkKeymap "n" "<leader>ghu" "<cmd>lua require('gitsigns').undo_stage_hunk()<cr>" "Undo Stage Hunk")
    (mkKeymap "n" "<leader>ghR" "<cmd>lua require('gitsigns').reset_buffer()<cr>" "Reset Buffer")
    (
      mkKeymap "n" "<leader>ghp" "<cmd>lua require('gitsigns').preview_hunk_inline()<cr>"
      "Preview Hunk Inline"
    )
    (
      mkKeymap "n" "<leader>ghb" "<cmd>lua require('gitsigns').blame_line({ full = true })<cr>"
      "Blame Line"
    )
    (mkKeymap "n" "<leader>ghB" "<cmd>lua require('gitsigns').blame()<cr>" "Blame Buffer")
    (mkKeymap "n" "<leader>gb" "<cmd>lua require('gitsigns').blame_line()<cr>" "Blame")
    (mkKeymap "n" "<leader>ghd" "<cmd>lua require('gitsigns').diffthis()<cr>" "Diff This")
    (mkKeymap "n" "<leader>ghD" "<cmd>lua require('gitsigns').diffthis('~')<cr>" "Diff This ~")
    (mkKeymap "n" "<leader>ghj" "<cmd>lua require('gitsigns').nav_hunk('next')<cr>" "Next Hunk")
    (mkKeymap "n" "<leader>ghk" "<cmd>lua require('gitsigns').nav_hunk('prev')<cr>" "Prev Hunk")

    (mkKeymap "n" "<leader>ghJ"
      (
        mkRaw # lua

        ''
          function()
            require 'gitsigns'.nav_hunk("last")
          end
        ''
      ) "Last Hunk")

    (mkKeymap "n" "<leader>ghK"
      (
        mkRaw # lua

        ''
          function()
            require 'gitsigns'.nav_hunk("first")
          end
        ''
      ) "First Hunk")

    (mkKeymap "n" "<leader>ghs" ":Gitsigns stage_hunk<CR>" "Stage Hunk")
    (mkKeymap "v" "<leader>ghs" ":Gitsigns stage_hunk<CR>" "Stage Hunk")
    (mkKeymap "n" "<leader>ghr" ":Gitsigns reset_hunk<CR>" "Reset Hunk")
    (mkKeymap "v" "<leader>ghr" ":Gitsigns reset_hunk<CR>" "Reset Hunk")

    (mkKeymap "o" "ih" ":<C-U>Gitsigns select_hunk<CR>" "GitSigns Select Hunk")
    (mkKeymap "x" "ih" ":<C-U>Gitsigns select_hunk<CR>" "GitSigns Select Hunk")

    (mkKeymap "n" "<leader>gw" "<cmd>WorktreePicker<cr>" "Worktrees")

    (mkKeymap "n" "<leader>gi" "<cmd>Gitignore<cr>" "Edit/Generate .gitignore")

    (mkKeymap "n" "<leader>gxo" "<cmd>GitConflictChooseOurs<cr>" "Choose Ours")
    (mkKeymap "n" "<leader>gxt" "<cmd>GitConflictChooseTheirs<cr>" "Choose Theirs")
    (mkKeymap "n" "<leader>gxb" "<cmd>GitConflictChooseBoth<cr>" "Choose Both")
    (mkKeymap "n" "<leader>gx0" "<cmd>GitConflictChooseNone<cr>" "Choose None")
    (mkKeymap "n" "<leader>gxl" "<cmd>GitConflictListQf<cr>" "List Conflicts")
    (mkKeymap "n" "<leader>gxj" "<cmd>GitConflictNextConflict<cr>" "Next Conflict")
    (mkKeymap "n" "<leader>gxk" "<cmd>GitConflictPrevConflict<cr>" "Prev Conflict")

    (mkKeymap "n" "<leader>gdo" "<cmd>DiffviewOpen<cr>" "Diffview Open")
    (mkKeymap "n" "<leader>gdc" "<cmd>DiffviewClose<cr>" "Diffview Close")
    (mkKeymap "n" "<leader>gdf" "<cmd>DiffviewFileHistory %<cr>" "File History")
    (mkKeymap "n" "<leader>gdF" "<cmd>DiffviewFileHistory<cr>" "Branch History")
    (mkKeymap "n" "<leader>gdt" "<cmd>DiffviewToggleFiles<cr>" "Toggle File Panel")
    (mkKeymap "n" "<leader>gdr" "<cmd>DiffviewRefresh<cr>" "Refresh")
  ];
}
