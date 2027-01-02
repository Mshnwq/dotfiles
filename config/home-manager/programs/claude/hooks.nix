# programs/claude/hooks.nix
# One option per hook, set in user.nix. workmux's status hooks are in workmux.nix.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.claude.hooks;
  rtk = "${pkgs.rtk}/bin/rtk";

  # What `rtk init -g` tells Claude about the condensed output, for this version.
  rtkRule = pkgs.runCommandLocal "RTK.md" { } ''
    export HOME=$TMPDIR XDG_CONFIG_HOME=$TMPDIR/.config CLAUDE_CONFIG_DIR=$TMPDIR/claude
    mkdir -p "$CLAUDE_CONFIG_DIR"
    ${rtk} init -g --no-patch --no-trust-filters >/dev/null
    grep -q "rtk bypass" "$CLAUDE_CONFIG_DIR/RTK.md"
    install -m 644 "$CLAUDE_CONFIG_DIR/RTK.md" $out
  '';

  command = matcher: cmd: [
    {
      inherit matcher;
      hooks = [
        {
          type = "command";
          command = cmd;
        }
      ];
    }
  ];

  readGuard = pkgs.writeShellApplication {
    name = "claude-read-guard";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
    ];
    text = builtins.readFile ./hooks/read-guard.sh;
  };
in
{
  options.claude.hooks = {
    readGuard.enable = lib.mkEnableOption "a guard that refuses to Read a text file over 60 KB in one go: search it, or read a part";
    rtk.enable = lib.mkEnableOption ''
      RTK: rewrites shell commands (`git status` -> `rtk git status`) so their
      output is compressed before it enters context. Rewrites only; permission
      prompts are unchanged, and `rtk bypass <cmd>` gives the raw output'';
  };

  config = lib.mkMerge [
    {
      # An empty list, not nothing: settings.json is merged, so a hook that is
      # only left out here would stay in the live file.
      programs.claude-code.settings.hooks = {
        PreToolUse = lib.mkDefault [ ];
        SessionStart = lib.mkDefault [ ];
      };
    }
    (lib.mkIf cfg.readGuard.enable {
      programs.claude-code.settings.hooks.PreToolUse = command "Read" (lib.getExe readGuard);
    })
    (lib.mkIf cfg.rtk.enable {
      home.packages = [ pkgs.rtk ]; # the rewritten commands call a bare `rtk`
      programs.claude-code = {
        settings.hooks.PreToolUse = command "Bash" "${rtk} hook claude";
        rules.rtk = rtkRule; # ~/.config/claude/rules/rtk.md, loaded with CLAUDE.md
      };
    })
  ];
}
