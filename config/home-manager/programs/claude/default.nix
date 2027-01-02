# programs/claude/default.nix
# Claude Code and its helpers. One file per topic; prompts are plain Markdown.
#   settings.nix     model, effort, env, theme
#   permissions.nix  claude.folders.{enable,allow}: where Claude may go; deny rules, from sops
#   box.nix          claude.box.enable: `claude-box`, the same limit enforced by the kernel
#   hooks.nix        claude.hooks.{rtk,readGuard}.enable (hooks/)
#   plugins.nix      claude.plugins.{mercat,status-toggles,turn-tokens,model-scope,caveman}.enable (mods/)
#   dash.nix         claude.dash.enable: `claude-dash`, running sessions and their cost
#   agents.nix       claude.agents.<name>.enable (agents/)
#   skills.nix       claude.skills.<name>.{enable,share}, from other repositories
#   vault.nix        `vault-skills`: copies the shared skills into the agents' vault
#   workmux.nix      claude.workmux.enable: a worktree and tmux window per agent
#   context.md       the global CLAUDE.md: loads every session, keep it small
# The model, agent and RTK choices are explained in ~/Desktop/Agent/TOKEN-OPTIMIZATION.md.
{
  config,
  lib,
  pkgs,
  ...
}:
# user.nix passes the claude.* options: (claude { ... })
settings: {
  imports = [
    { claude = settings; }
    ./settings.nix
    ./permissions.nix
    ./box.nix
    ./hooks.nix
    ./plugins.nix
    ./dash.nix
    ./skills.nix
    ./agents.nix
    ./vault.nix
    ./workmux.nix
  ];

  programs.claude-code = {
    enable = true;
    package = pkgs.claude-code; # the `llm-agents` pin; nixpkgs' lags
    # Not ~/.claude, so home-manager exports CLAUDE_CONFIG_DIR.
    configDir = "${config.xdg.configHome}/claude";
    context = lib.mkBefore (builtins.readFile ./context.md); # hooks.nix adds RTK's part
  };
}
