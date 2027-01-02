# programs/claude/plugins.nix
# One option per plugin, set in user.nix. A plugin is a bundle: read what is in
# it first (hooks run code on this laptop, each skill costs its description in
# every session). When only one skill of it is wanted, take that in skills.nix.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.claude.plugins;

  # Our own, in mods/. Test one after an edit: `claude plugin test mods/<name>`.
  # It runs in Claude Code with its PATH, so the tools it calls are pinned here.
  mod =
    name:
    pkgs.runCommandLocal name { } ''
      cp -r ${./mods}/${name} $out
      chmod -R u+w $out
      rm $out/hooks/*.test.tsx $out/tsconfig.json
      sed -i "s|\['jq',|['${pkgs.jq}/bin/jq',|; s|\['git',|['${pkgs.git}/bin/git',|" $out/hooks/register.tsx
    '';
in
{
  options.claude.plugins = {
    mercat.enable = lib.mkEnableOption "mercat: draws mermaid blocks in replies as diagrams, and adds /mercat <file>";
    status-toggles.enable = lib.mkEnableOption "the status line: model, git, compactions, tokens, and the context, 5h and weekly bars (figures on hover, /bars hides the limits)";
    turn-tokens.enable = lib.mkEnableOption "the tokens of each turn under its duration line";
    model-scope.enable = lib.mkEnableOption "/model and /effort without changing the global default: Enter is for this session, `s` for this project (.claude/settings.local.json)";
    caveman.enable = lib.mkEnableOption "the whole caveman plugin: terse replies from the start of every session, subagents too, and 21 more skills. Excludes claude.skills.caveman";
  };

  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = !(cfg.caveman.enable && config.claude.skills.caveman.enable);
          message = "claude.plugins.caveman already contains claude.skills.caveman: enable only one of them (user.nix).";
        }
      ];
    }

    (lib.mkIf cfg.mercat.enable {
      programs.claude-code.plugins.mercat = "${pkgs.nix-packages.mercat.src}/mods/mercat";

      # the plugin runs `mercat` from PATH
      home.packages = [
        (pkgs.symlinkJoin {
          name = "mercat";
          buildInputs = [ pkgs.makeWrapper ];
          paths = [ pkgs.nix-packages.mercat ];
          postBuild = ''
            wrapProgram $out/bin/mercat --add-flags "--theme ansi"
          '';
        })
      ];
    })

    (lib.mkIf cfg.status-toggles.enable {
      programs.claude-code.plugins.status-toggles = mod "status-toggles";
    })

    (lib.mkIf cfg.turn-tokens.enable {
      programs.claude-code.plugins.turn-tokens = mod "turn-tokens";
    })

    (lib.mkIf cfg.model-scope.enable {
      programs.claude-code.plugins.model-scope = mod "model-scope";
    })

    # Not named `caveman`: that folder is the skill's, and home-manager cannot
    # replace a folder with a link, or back, when switching between the two.
    (lib.mkIf cfg.caveman.enable {
      programs.claude-code.plugins.caveman-plugin = pkgs.caveman;
    })
  ];
}
