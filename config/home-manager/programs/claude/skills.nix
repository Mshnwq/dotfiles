# programs/claude/skills.nix
# Every global skill, whoever wrote it. This repo is the source of truth; the
# agents' vault only gets copies. A project's own skills go in its .claude/skills/.
#
# Adding one from the internet:
#   1. Take it from the tool's own authors if they publish one; a skill index
#      only helps to find the repository.
#   2. Read all of it, scripts too: they run on this laptop.
#   3. Add the repository's URL to .tack/pins.toml (group `skills`), run
#      `tack update <pin>`, and use `fromRepo "<pin>" "<folder>"` below. Later,
#      `tack update skills` moves them all: read the diff.
#      A tool from nixpkgs that has the skill in its repository needs no pin:
#      `folder pkgs.<tool>.src "<folder>"` keeps both at one version.
#      A personal repository can disappear: copy the skill into skills/<name>/
#      instead, if its licence allows that here (this repo is public).
#   4. List it below, off by default, and turn it on in user.nix.
#   5. Nothing private in it: set `share = true` there, switch, run `vault-skills`
#      (vault.nix), then review and push the vault.
# An agent's own proposal goes the same way: read it, copy it here, list it.
# Each skill costs its description in every session, unless it sets
# `disable-model-invocation`.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.claude;
  enabled = lib.filterAttrs (_: s: s.enable) cfg.skills;

  # One folder of a source, copied out so the rest stays out of the closure.
  folder =
    src: dir:
    pkgs.runCommandLocal (baseNameOf dir) { } ''
      cp -r ${src}/${dir} $out
    '';
  # ... of a repository pinned in .tack/pins.toml
  pins = import ../../.tack { };
  fromRepo = pin: folder pins.${pin};
in
{
  options.claude = {
    skills = lib.mkOption {
      default = { };
      description = "Global skills. `enable` and `share` are independent, and can be set in user.nix.";
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, config, ... }: {
            options = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Whether to install it for Claude on this laptop.";
              };
              source = lib.mkOption {
                type = with lib.types; either path (attrsOf path);
                description = "The skill's folder, with SKILL.md in it; or several, by name, for skills that need each other.";
              };
              folders = lib.mkOption {
                internal = true;
                readOnly = true;
                default =
                  if lib.types.path.check config.source then { ${name} = config.source; } else config.source;
              };
              share = lib.mkEnableOption "copying it into the vault with `vault-skills`, for the agents outside this laptop";
            };
          }
        )
      );
    };
  };

  config = {
    claude.skills = {
      # From mattpocock/skills (MIT), one by one.
      # A debugging loop for hard bugs: reproduce, minimise, then hypothesise.
      diagnosing-bugs = {
        enable = lib.mkDefault false;
        share = lib.mkDefault false;
        source = fromRepo "mattpocock-skills" "skills/engineering/diagnosing-bugs";
      };
      # /grill-me: an interview about a plan. /grill-with-docs: the same, and writes
      # GLOSSARY.md and docs/adr/ in the repo. Both only call the other two.
      grill = {
        enable = lib.mkDefault false;
        share = lib.mkDefault false;
        source = {
          grill-me = fromRepo "mattpocock-skills" "skills/productivity/grill-me";
          grill-with-docs = fromRepo "mattpocock-skills" "skills/engineering/grill-with-docs";
          grilling = fromRepo "mattpocock-skills" "skills/productivity/grilling";
          domain-modeling = fromRepo "mattpocock-skills" "skills/engineering/domain-modeling";
        };
      };

      # cachix's own, from the source of the installed devenv: always its version.
      devenv-setup = {
        enable = lib.mkDefault false;
        share = lib.mkDefault false;
        source = folder pkgs.devenv.src "docs/public/.well-known/agent-skills/devenv-setup";
      };

      # Terse voice for the session, started with /caveman. Only the skill, so
      # `/caveman ultra|wenyan` point at skills that are not installed. Off by
      # default: choose it or claude.plugins.caveman (plugins.nix), not both.
      caveman = {
        enable = lib.mkDefault false;
        share = lib.mkDefault false;
        source = pkgs.caveman.skill;
      };
    };

    programs.claude-code.skills = lib.concatMapAttrs (_: s: s.folders) enabled;
  };
}
