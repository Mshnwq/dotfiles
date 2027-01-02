# programs/claude/dash.nix
# claude.dash.enable: `claude-dash`, the running Claude sessions by project with
# their status and cost, and prefix+u in tmux. workmux's dashboard (prefix+a) is
# the one to jump to an agent; the 5h and weekly limits are in the status line.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.claude.dash.enable = lib.mkEnableOption "claude-dash: running Claude sessions with their cost, on prefix+u in tmux";

  config = lib.mkIf config.claude.dash.enable {
    home.packages = [
      (pkgs.writeShellApplication {
        name = "claude-dash";
        # `claude` comes from PATH: the one that runs the sessions
        runtimeInputs = [
          pkgs.ccusage
          pkgs.coreutils
          pkgs.jq
        ];
        text = builtins.readFile ./dash.sh;
      })
    ];

    programs.tmux.extraConfig = lib.mkAfter ''
      #: claude: running sessions and their cost
      bind u display-popup -h 30 -w 110 -E "claude-dash"
    '';
  };
}
