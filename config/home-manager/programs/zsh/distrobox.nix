# programs/zsh/distrobox.nix
#
# A prompt indicator for being inside a distrobox: a coloured "⬢ <box name>"
# segment, so a shell in a box is never mistaken for the host's.
#
#   zsh.distroboxIndicator.enable   defaults to "the distrobox module is part of
#                                   this configuration" (user.nix imports it),
#                                   so enabling distrobox turns this on.
#
# distrobox sets $CONTAINER_ID (the box's name) in every box, which is what the
# segment keys on; outside a box it renders nothing.
#
# TWO PLACES NEED IT, because a box's shell has either your $HOME or its own:
#  1. Boxes that share your $HOME load your zshrc, so the indicator is a
#     Powerlevel10k segment added to the prompt here.
#  2. A box with its OWN home (distrobox.vpnbox: --home) has no ~/.zshrc, so zsh
#     would start its first-run wizard, and your zshrc does not work there
#     (gitstatus and zle choke on the different $HOME). `boxRc` is a small
#     standalone zshrc for those homes; programs/distrobox.nix links it in.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.zsh.distroboxIndicator;

  # Standalone prompt for a box's own $HOME. Extra settings go in ~/.zshrc.local
  # (this file is a read-only store link).
  boxRc = pkgs.writeText "zshrc-distrobox" ''
    # Managed by home-manager (zsh.distroboxIndicator). Put your own settings
    # in ~/.zshrc.local.
    setopt PROMPT_SUBST AUTO_CD HIST_IGNORE_DUPS SHARE_HISTORY
    HISTFILE=$HOME/.zsh_history HISTSIZE=5000 SAVEHIST=5000
    bindkey -e
    autoload -Uz compinit && compinit -u
    PROMPT='%K{${toString cfg.color}}%F{0} ⬢ $CONTAINER_ID %f%k %F{blue}%~%f %# '
    [[ -r $HOME/.zshrc.local ]] && source $HOME/.zshrc.local
  '';
in
{
  options.zsh.distroboxIndicator = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = config ? distrobox;
      defaultText = lib.literalExpression "config ? distrobox";
      description = "Show a \"⬢ <box>\" segment in the prompt when inside a distrobox.";
    };
    color = lib.mkOption {
      type = lib.types.ints.between 0 255;
      default = 135;
      description = "Background colour of the segment (256-colour index).";
    };
    boxRc = lib.mkOption {
      type = lib.types.path;
      readOnly = true;
      internal = true;
      default = boxRc;
      description = "Minimal zshrc for a box with its own $HOME (used by programs/distrobox.nix).";
    };
  };

  config = lib.mkIf cfg.enable {
    # Order 1600: after config.nix's mkAfter block (1500), which sources
    # .p10k.zsh and so sets the element lists this prepends to.
    programs.zsh.initContent = lib.mkOrder 1600 ''
      # distrobox indicator (zsh.distroboxIndicator)
      function prompt_distrobox() {
        [[ -n $CONTAINER_ID ]] || return
        p10k segment -b ${toString cfg.color} -f 0 -i '⬢' -t "''${CONTAINER_ID//\%/%%}"
      }
      typeset -g POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(distrobox "''${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[@]}")
      (( ! $+functions[p10k] )) || p10k reload
    '';
  };
}
