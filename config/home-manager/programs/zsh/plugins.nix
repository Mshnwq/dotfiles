# programs/zsh/plugins.nix
{
  pkgs,
  ...
}:
let
  # PERF step 08: zcompile every *.zsh in a plugin at build time. The store gives
  # source and .zwc equal mtimes, which zsh accepts (verified), so plugins load
  # from bytecode. A file that fails to compile is skipped and keeps loading from
  # source, so this can never break a plugin.
  zcompiled =
    plugin:
    plugin
    // {
      src =
        pkgs.runCommand "${plugin.name}-zcompiled"
          {
            nativeBuildInputs = [ pkgs.zsh ];
          }
          ''
            cp -rL ${plugin.src} $out
            chmod -R u+w $out
            find $out -type f -name '*.zsh' -print0 |
              while IFS= read -r -d "" f; do
                zsh -fc 'zcompile -R -- "$1.zwc" "$1"' _ "$f" 2>/dev/null || echo "zcompile skipped: $f"
              done
          '';
    };
in
{
  plugins = builtins.mapAttrs (_: zcompiled) {
    history-substring-search = {
      name = pkgs.zsh-history-substring-search.pname;
      src = pkgs.zsh-history-substring-search.src;
    };
    syntax-highlighting = {
      name = pkgs.zsh-syntax-highlighting.pname;
      src = pkgs.zsh-syntax-highlighting.src;
    };
    autosuggestions = {
      name = pkgs.zsh-autosuggestions.pname;
      src = pkgs.zsh-autosuggestions.src;
    };
    nix-shell = {
      name = "zsh-nix-shell";
      file = "nix-shell.plugin.zsh";
      src = pkgs.fetchFromGitHub {
        owner = "chisui";
        repo = "zsh-nix-shell";
        rev = "v0.8.0";
        sha256 = "1lzrn0n4fxfcgg65v0qhnj7wnybybqzs4adz7xsrkgmcsr0ii8b7";
      };
    };
    fzf-tab = {
      name = "fzf-tab";
      src = pkgs.zsh-fzf-tab.src;
      file = "fzf-tab.zsh"; # because different name on pkgs
    };
    fzf = {
      name = "fzf-zsh-plugin";
      # PERF step 04: upstream forks 3 subshells on every startup
      # ($(dirname $0), $(_fzf_preview), $(printf ...)). The patch swaps each for
      # a fork-free zsh equivalent producing byte-identical exports (verified).
      # applyPatches fails the build if upstream ever changes these lines.
      src = pkgs.applyPatches {
        name = "fzf-zsh-plugin-no-forks";
        src = pkgs.fetchFromGitHub {
          owner = "unixorn";
          repo = "fzf-zsh-plugin";
          rev = "04ae801499a7844c87ff1d7b97cdf57530856c65";
          hash = "sha256-FEGhx36Z5pqHEOgPsidiHDN5SXviqMsf6t6hUZo+I8A=";
        };
        patches = [ ./patches/fzf-zsh-plugin-no-forks.patch ];
      };
    };
  };
}
