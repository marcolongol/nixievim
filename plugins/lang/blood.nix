{
  inputs,
  pkgs,
  ...
}: {
  # Filetype, indentation, Tree-sitter highlighting and `blood lsp`. Blood has
  # no formatter yet.
  extraPlugins = [inputs.blood-nix.packages.${pkgs.stdenv.hostPlatform.system}.blood-nvim];

  # `blood` comes from the project's dev shell, here and for the language
  # server: its version has to match the project.
  plugins.lint = {
    lintersByFt.blood = ["blood"];
    # `blood lint` only works inside a project, and prints paths relative to
    # its root.
    customLinters.blood = ''
      function()
        return {
          cmd = vim.fn.executable("blood") == 1 and "blood" or "true", -- nothing to run outside a dev shell
          args = { "lint" },
          stream = "stderr",
          cwd = vim.fs.root(0, "workspace.blood") or vim.fs.root(0, "package.blood"),
          ignore_exitcode = true,
          parser = require("lint.parser").from_pattern(
            "^(.-):(%d+):(%d+): (%a+) lint%[([%w_]+)%] (.+)$",
            { "file", "lnum", "col", "severity", "code", "message" },
            {
              error = vim.diagnostic.severity.ERROR,
              warning = vim.diagnostic.severity.WARN,
              advice = vim.diagnostic.severity.HINT,
            },
            { source = "blood lint" }
          ),
        }
      end
    '';
  };
}
