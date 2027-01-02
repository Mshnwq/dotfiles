# programs/claude/settings.nix
# Merged into the writable settings.json, which keeps what the app writes
# (/model, /effort, /config). Removing a key here does NOT remove it there: set
# it to the value you want, or delete it from the live file.
{
  programs.claude-code = {
    mutableSettings = true;
    settings = {
      # Cheap default, escalate deliberately: /model and /effort leave it alone
      # (mods/model-scope): Enter is for the session, `s` for the project.
      # A project's own: `model` and `effortLevel` in its .claude/settings.json or
      # settings.local.json.
      model = "sonnet";
      effortLevel = "medium";
      modelSettings = {
        "claude-opus-5-6".effortLevel = "high";
        "claude-sonnet-5-6".effortLevel = "medium";
        "claude-haiku-5-5".effortLevel = "low";
      };

      env = {
        # Default for subagents; an agent's own `model:` still wins. Do NOT add
        # CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1 (shallow reviews).
        CLAUDE_CODE_SUBAGENT_MODEL = "haiku";
        # cap on a single MCP tool result (default 25000)
        MAX_MCP_OUTPUT_TOKENS = "15000";
        # Never ANTHROPIC_MODEL, here or in a devenv: it beats every settings file.
      };

      # background requests that spend tokens while you are away
      promptSuggestionEnabled = false; # suggestion after every response
      awaySummaryEnabled = false; # recap after 5+ min away
      idleCompaction = false; # compacting a session left open

      theme = "custom:dots";
    };
  };

  # dark-ansi (follows the terminal's wal palette) with a darker side panel
  # (plan review, diff, mod panes).
  xdg.configFile."claude/themes/dots.json" = {
    force = true; # replaces a hand-made preview copy
    text = builtins.toJSON {
      name = "dots";
      base = "dark-ansi";
      overrides.composerSidebarBackground = "ansi:black";
    };
  };
}
