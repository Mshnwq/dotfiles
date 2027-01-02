# programs/claude/box.nix
# claude.box.enable: `claude-box`, Claude Code locked to one project by the
# kernel (Landlock, through landrun). Scripts and hooks are held too, which the
# rules in permissions.nix cannot do. Nix builds, podman, tmux and git over SSH
# do not work inside: use plain `claude` for those. Study: .claude/LANDLOCK.md
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # "~/x" from user.nix; $HOME must stay unexpanded until the script runs
  path =
    p:
    if lib.hasPrefix "~/" p then
      ''"$HOME"/${lib.escapeShellArg (lib.removePrefix "~/" p)}''
    else
      lib.escapeShellArg p;
in
{
  options.claude.box.enable = lib.mkEnableOption "claude-box: Claude Code that can only reach the project it is started in";

  config = lib.mkIf config.claude.box.enable {
    home.packages = [
      (pkgs.writeShellApplication {
        name = "claude-box";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.git
          pkgs.landrun
          config.programs.claude-code.finalPackage
        ];
        text = ''
          extra=(${lib.concatMapStringsSep " " path (lib.remove "/nix/store" config.claude.folders.allow)})
          ${builtins.readFile ./box.sh}'';
      })
    ];
  };
}
