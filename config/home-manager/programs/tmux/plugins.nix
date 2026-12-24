# programs/tmux/plugins.nix
{
  lib,
  pkgs,
  config,
  ...
}:
let
  # Upstream plugins from nixpkgs plus local patches, replacing the old
  # mshnwq/tmux-dracula and mshnwq/tmux-floax forks. They follow nixpkgs
  # bumps; if a bump makes a patch fail, the build fails loudly: rebase the
  # patch in ./patches against the new src.
  #
  # dracula: kitty status segment (@dracula-plugins "kitty"),
  #   @dracula-invert-select-window-fg, public IP via dig/OpenDNS.
  tmux-dracula = pkgs.tmuxPlugins.dracula.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./patches/dracula-kitty-invert-dig.patch ];
    postPatch = (old.postPatch or "") + ''
      install -m755 ${./patches/dracula-kitty.sh} scripts/kitty.sh
    '';
  });
  # floax: @floax-x / @floax-y popup position, lock/unlock in the menu.
  tmux-floax = pkgs.tmuxPlugins.tmux-floax.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./patches/floax-position-lock-menu.patch ];
  });
in
{
  plugins = {
    dracula = {
      plugin = tmux-dracula;
      defaultEnable = false;
      extraConfig = lib.concatStringsSep "\n" [
        ''
          source-file ~/.config/tmux/pywal.conf
          set -g @dracula-show-powerline true
          set -g @dracula-border-contrast true
          set -g @dracula-show-flags true
          set -g @dracula-show-left-icon session
          set -g @dracula-clients-minimum 1
          set -g @dracula-transparent-powerline-bg true
          set -g @dracula-invert-select-window-fg true
        ''
        (
          if config.tmux.server.enable then
            ''
              set -g @dracula-show-left-sep \ue0b8
              set -g @dracula-show-right-sep \ue0ba
              set -g @dracula-inverse-divider \ue0be
              set -g @dracula-plugins "network-public-ip"
              # upstream defaults this label to "IP"; the fork showed none
              set -g @dracula-network-public-ip-label ""
              set -g @dracula-network-public-ip-colors "mpc_bg mpc_fg"
            ''
          else
            ''
              set -g @dracula-show-left-sep \ue0bc
              set -g @dracula-show-right-sep \ue0be
              set -g @dracula-inverse-divider \ue0ba
              set -g @dracula-plugins "kitty"
              set -g @dracula-kitty-colors "mpc_bg mpc_fg"
            ''
        )
      ];
    };
    floax = {
      plugin = tmux-floax;
      defaultEnable = false;
      extraConfig = ''
        # M- means "hold Meta/Alt"
        #: Floating pane
        set -g @floax-bind '-n M-p'
        #: Floating pane menu
        set -g @floax-bind-menu 'P'
        set -g @floax-width '50%'
        set -g @floax-height '50%'
        # set -g @floax-x 'R'
        # lower left
        set -g @floax-x 'P'
        set -g @floax-y 'P'
        # Options: black, red
        set -g @floax-border-color 'blue'
        set -g @floax-text-color 'white'
        set -g @floax-change-path 'false'
        set -g @floax-session-name 'floax'
        set -g @floax-title '─'
      '';
    };
    yank = {
      plugin = pkgs.tmuxPlugins.yank;
      defaultEnable = false;
      extraConfig = ''
        set -g @yank_with_mouse on
      '';
    };
    # Sessions survive a closed terminal or a shutdown: continuum saves every
    # 5 minutes and restores when the tmux server next starts. Windows, panes,
    # paths and pane text come back; running programs do not (an agent pane is
    # a shell again: `claude --continue`).
    resurrect = {
      plugin = pkgs.tmuxPlugins.resurrect;
      defaultEnable = false;
      order = 90;
      extraConfig = ''
        set -g @resurrect-dir '${config.xdg.dataHome}/tmux/resurrect'
        set -g @resurrect-capture-pane-contents 'on'
      '';
    };
    continuum = {
      plugin = pkgs.tmuxPlugins.continuum;
      defaultEnable = false;
      order = 100; # last
      extraConfig = ''
        set -g @continuum-restore 'on'
        set -g @continuum-save-interval '5'
      '';
    };
    fzf = {
      plugin = pkgs.tmuxPlugins.tmux-fzf;
      defaultEnable = false;
      extraConfig = ''
        TMUX_FZF_LAUNCH_KEY="z"
      '';
    };
  };
}
