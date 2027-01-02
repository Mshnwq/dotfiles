# programs/claude/agents.nix
# Subagents that keep noisy work out of the main context, on a cheap model.
# Off by default: turn them on in user.nix. A project's own go in its devenv.nix. Reviews are the built-in /code-review.
{ config, lib, ... }:
let
  enabled = lib.filterAttrs (_: a: a.enable) config.claude.agents;
in
{
  options.claude.agents = lib.mkOption {
    default = { };
    description = "Global subagents, turned on in user.nix. A project's own go in its devenv.nix.";
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Whether to install it for Claude on this laptop.";
          };
          source = lib.mkOption {
            type = lib.types.path;
            description = "The agent's Markdown file.";
          };
          use = lib.mkOption {
            type = lib.types.str;
            description = "When to use it: a line in the global CLAUDE.md while it is enabled.";
          };
        };
      }
    );
  };

  config = {
    claude.agents = {
      code-finder = {
        enable = lib.mkDefault false;
        source = ./agents/code-finder.md;
        use = "Use the code-finder agent to locate files and code; use Explore to understand how something works.";
      };
      test-checker = {
        enable = lib.mkDefault false;
        source = ./agents/test-checker.md;
        use = "Use the test-checker agent for test runs.";
      };
    };

    programs.claude-code = {
      agents = lib.mapAttrs (_: a: a.source) enabled;
      context = lib.mkIf (enabled != { }) (
        "## Agents\n" + lib.concatMapStrings (a: "- ${a.use}\n") (lib.attrValues enabled)
      );
    };
  };
}
