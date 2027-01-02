# programs/claude/permissions.nix
# claude.folders: an allow list. Claude's file tools, and the shell commands it
# can analyse, only reach the folder a session starts in and `allow` (below). Start in
# a project, never in ~ or ~/Documents. `/add-dir` opens one more for a session.
# A script that opens a file itself gets past this: that is what box.nix is for.
#
# permissions.deny, kept in sops so the paths stay out of git. The secret is a
# JSON array of rules, edited with `sops secrets/primary.yaml`:
#   claude-deny: |
#     ["Read(~/some/private/dir/**)", "Read(./.env)"]
# It must exist in BOTH primary.yaml and dummy.yaml: a key missing from the
# active file makes sops-nix fail every secret, not just this one.
# Merged with home-manager's own merger (atomic, keeps mode 600), after the
# declared settings and after sops-nix has decrypted this generation's secrets.
# Like any declared array it replaces the live list, so a deny rule added
# through /permissions is dropped on the next switch: add it here.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) hm;
  cfg = config.claude.folders;
  settingsPath = "${config.programs.claude-code.configDir}/settings.json";
  denySecret = config.sops.secrets.claude-deny.path;
in
{
  options.claude.folders = {
    enable = lib.mkEnableOption "keeping Claude inside its working folder and `allow`";
    allow = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "More folders Claude may read and change in every session, and in claude-box.";
    };
  };

  # The list. What user.nix sets is added to it.
  config.claude.folders.allow = [
    "/nix/store" # read-only anyway
    config.claude.vault # the agents' vault
  ];

  # Always set: a key that is only left out stays in the live settings.json.
  config.programs.claude-code.settings.permissions = {
    blockReadsOutsideWorkingDirectories = cfg.enable;
    blockWritesOutsideWorkingDirectories = cfg.enable;
    additionalDirectories = lib.optionals cfg.enable (
      # the files a skill refers to; not in `allow`, or claude-box could change them
      cfg.allow ++ [ "${config.programs.claude-code.configDir}/skills" ]
    );
  };

  config.sops.secrets.claude-deny.mode = "0400";

  config.home.activation.claudeCodeDenyRules =
    hm.dag.entryAfter
      [
        "claudeCodeSettings"
        "sops-nix"
      ]
      ''
        denyFile=${lib.escapeShellArg denySecret}
        if [[ ! -f $denyFile ]]; then
          warnEcho ${lib.escapeShellArg "claude-deny secret missing at ${denySecret}; Claude deny rules left unchanged"}
        # Check the secret before merging: a bad one used to abort the whole
        # activation with only a byte offset. Now it names the line, shows
        # it with its neighbours, and skips the merge so the rest of the
        # switch still runs (the deny rules already in settings.json stay).
        elif ! denyErr=$(${lib.getExe pkgs.jq} -e 'if type == "array" then length >= 0 else error("must be a JSON array of rules") end' "$denyFile" 2>&1 >/dev/null); then
          errorEcho "sops secret claude-deny is not valid JSON: $denyErr"
          denyLine=$(printf '%s' "$denyErr" | ${pkgs.gnused}/bin/sed -n 's/.*line \([0-9][0-9]*\).*/\1/p' | ${pkgs.coreutils}/bin/head -n 1)
          if [[ -n $denyLine ]]; then
            errorEcho "claude-deny around line $denyLine (a missing comma shows on the line before the one jq names):"
            ${pkgs.gawk}/bin/awk -v l="$denyLine" 'NR >= l - 2 && NR <= l + 1 { printf "  %4d | %s\n", NR, $0 }' "$denyFile" >&2
          fi
          warnEcho "Claude deny rules left unchanged; fix with: sops secrets/primary.yaml (key claude-deny), then switch again"
        else
          ${hm.generators.mkImpureConfigMerger {
            inherit pkgs;
            path = settingsPath;
            staticSettings = denySecret;
            format = "json";
            empty = "{}";
            mode = "600";
            jqOperation = ''if ($static | type) == "array" then $dynamic * {permissions: {deny: $static}} else error("sops secret claude-deny must be a JSON array") end'';
            verboseMsg = "Merging sops secret claude-deny into ${settingsPath}";
          }}
        fi
      '';
}
