# programs/claude/vault.nix
# `vault-skills`: copies the skills with `share = true` into the agents' vault as
# real files: the jails clone it, and a store link would be broken there. Never commits or pushes.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.claude;
  shared = lib.concatMapAttrs (_: s: s.folders) (lib.filterAttrs (_: s: s.share) cfg.skills);
in
{
  options.claude.vault = lib.mkOption {
    type = lib.types.str;
    default = "${config.home.homeDirectory}/Documents/Obsidian/Agents";
    description = "The agents' shared vault, a clone of `obsidian-agents`. Nothing private: workers read it.";
  };

  config.home.packages = [
    (pkgs.writeShellApplication {
      name = "vault-skills";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.diffutils
        pkgs.git
        pkgs.rsync
      ];
      text = ''
        vault=${lib.escapeShellArg cfg.vault}
        declare -A skills=(${
          lib.concatStrings (
            lib.mapAttrsToList (
              name: src: " [${lib.escapeShellArg name}]=${lib.escapeShellArg "${src}"}"
            ) shared
          )
        } )
        ${builtins.readFile ./vault-skills.sh}
      '';
    })
  ];
}
