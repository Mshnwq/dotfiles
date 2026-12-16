# modules/wal.nix
#
# Lets a program module declare its own pywal target instead of hard-coding it
# in local/bin/executer/wal.sh. Each target becomes a bash function `_<name>`
# in ~/.config/wal/targets.sh, which wal.sh sources right after its own
# auto=( ) / manual=( ) arrays, so a Nix target shows up in the Executer wal
# picker (`wal.sh --get`), in `wal.sh --theme <name>`, and, when auto, in
# `wal.sh --all`.
#
# Hooks run inside wal.sh, each as its own job writing to
# ~/.local/state/wal/logs/<run>/<name>.log, and may use its helpers: _relaunch,
# log, warn, error (these also reach the run's run.log), $color0..15, $wallpaper_path, $WAL_CACHE, $WAL_STATE. Read the palette from
# $WAL_CACHE / $color*, not ~/.cache/wal: `wal.sh --theme <name> --wallpaper
# <img>` points them at a one-off render. Escape bash `${...}` as `''${...}`.
#
#   wal.targets.telegram = {
#     mode = lib.mkDefault "auto";   # "auto" | "manual" | "off"
#     hook = ''
#       ...
#     '';
#   };
#
# files: config files themed from a pywal output. The app reads a per-target
# copy in ~/.local/state/wal/targets/<name>/<file name>, which wal.sh refreshes from
# $WAL_CACHE right before the hook runs, so --wallpaper reaches it too:
#
#   wal.targets.yazi.files."yazi/theme.toml" = "custom-yazi.toml";
#
# `wal.sh --theme <name>` reads the global cache. `--wallpaper <img>` is a
# one-off render for that run. `--pin <img>` also saves <img> in
# .../targets/<name>/wallpaper, which `wal.sh --all` uses for that target until
# `wal.sh --theme <name> --unpin`.
#
# To try a hook out without a switch, drop config/wal/hooks.d/<name>.sh (stowed
# to ~/.config/wal/hooks.d): while it exists, wal.sh sources it instead of
# _<name>; delete it to fall back to the Nix hook.
#
# See .claude/PYWAL.md section 6.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) types mkOption;
  cfg = config.wal;

  targetType = types.submodule (
    { config, ... }:
    {
      options = {
        mode = mkOption {
          type = types.enum [
            "auto"
            "manual"
            "off"
          ];
          default = "auto";
          description = ''
            auto: listed in the wal picker and run by `wal.sh --all`.
            manual: listed in the picker only.
            off: no wal.sh function; `files` link straight to ~/.cache/wal
            (global theme, no restart, no pin).
          '';
        };
        listed = mkOption {
          type = types.bool;
          default = config.hook != "";
          defaultText = lib.literalExpression ''hook != ""'';
          description = ''
            Show the target in `wal.sh --get` (the Executer wal picker). Off by
            default for files-only targets; `wal.sh --theme <name>` still works.
          '';
        };
        timeout = mkOption {
          type = types.nullOr types.ints.positive;
          default = null;
          description = ''
            Seconds the target may run before wal.sh kills it (and its child
            processes) and records it as timed out. null: wal.sh's WAL_TIMEOUT (120).
          '';
        };
        hook = mkOption {
          type = types.lines;
          default = "";
          description = "Body of the bash function _<name>, run inside wal.sh. Empty: only `files` are refreshed.";
        };
        files = mkOption {
          type = types.attrsOf types.str;
          default = { };
          example = {
            "yazi/theme.toml" = "custom-yazi.toml";
          };
          description = ''
            Config path (relative to ~/.config) -> pywal output in ~/.cache/wal.
            The config path links to a per-target copy that wal.sh refreshes
            from $WAL_CACHE before the hook runs.
          '';
        };
        packages = mkOption {
          type = types.listOf types.package;
          default = [ ];
          description = "Packages the hook needs, added to home.packages.";
        };
      };
    }
  );

  walCache = "${config.xdg.cacheHome}/wal";
  # wal.sh uses ${XDG_STATE_HOME:-~/.local/state}/wal/targets: keep them equal.
  stateDir = "${config.xdg.stateHome}/wal/targets";
  copyOf = name: path: "${stateDir}/${name}/${baseNameOf path}";

  allFiles = lib.concatLists (
    lib.mapAttrsToList (
      name: t:
      lib.mapAttrsToList (path: src: {
        inherit name path src;
        inherit (t) mode;
      }) t.files
    ) cfg.targets
  );
  # Paths go through bash word splitting and `=` pairs in targets.sh.
  safePath = p: builtins.match "[A-Za-z0-9._@+-][A-Za-z0-9._@+/-]*" p != null && !lib.hasInfix ".." p;

  active = lib.filterAttrs (_: t: t.mode != "off") cfg.targets;
  namesWith = mode: builtins.attrNames (lib.filterAttrs (_: t: t.mode == mode) active);

  indent =
    s:
    lib.concatMapStrings (l: if l == "" then "\n" else "  ${l}\n") (
      lib.splitString "\n" (lib.removeSuffix "\n" s)
    );

  toFunction = name: t: ''
    declare -F _${name} >/dev/null &&
      error "wal target '${name}' is defined in wal.sh and in Nix"
    _${name}() {
    ${indent (if t.hook == "" then ":" else t.hook)}}

  '';

  toTimeout =
    name: t: lib.optionalString (t.timeout != null) "wal_timeout[${name}]=${toString t.timeout}\n";

  toFiles =
    name: t:
    lib.optionalString (t.files != { }) ''
      wal_files[${name}]="${
        lib.concatStringsSep " " (lib.mapAttrsToList (path: src: "${src}=${path}") t.files)
      }"
    '';

  script = ''
    # Generated by modules/wal.nix. Do not edit.
    # Sourced by local/bin/executer/wal.sh after its auto/manual arrays.

    ${lib.concatStrings (lib.mapAttrsToList toFunction active)}${lib.concatStrings (lib.mapAttrsToList toFiles active)}${lib.concatStrings (lib.mapAttrsToList toTimeout active)}auto+=(${lib.concatStringsSep " " (namesWith "auto")})
    manual+=(${lib.concatStringsSep " " (namesWith "manual")})
    unlisted+=(${
      lib.concatStringsSep " " (builtins.attrNames (lib.filterAttrs (_: t: !t.listed) active))
    })
  '';

  # A typo in a hook fails the build, not the next wallpaper change.
  # SC2034: auto/manual are used by wal.sh. SC2154: wal.sh sets $color*, etc.
  targetsFile =
    pkgs.runCommand "wal-targets.sh"
      {
        nativeBuildInputs = [ pkgs.shellcheck ];
        inherit script;
        passAsFile = [ "script" ];
      }
      ''
        cp "$scriptPath" "$out"
        bash -n "$out"
        shellcheck --shell=bash --severity=warning --exclude=SC2034,SC2154 "$out"
      '';
in
{
  options.wal.targets = mkOption {
    type = types.attrsOf targetType;
    default = { };
    description = "pywal targets that wal.sh picks up from ~/.config/wal/targets.sh.";
  };

  config = lib.mkIf (cfg.targets != { }) {
    assertions = [
      {
        assertion = lib.all (n: builtins.match "[a-z][a-z0-9_]*" n != null) (
          builtins.attrNames cfg.targets
        );
        message = "wal.targets names must match [a-z][a-z0-9_]* (they become bash functions).";
      }
      {
        # the copy is named after the file only, and `wallpaper` is the pin
        assertion = lib.all (
          t:
          let
            names = map baseNameOf (lib.attrNames t.files);
          in
          lib.length names == lib.length (lib.unique names) && !(lib.elem "wallpaper" names)
        ) (lib.attrValues cfg.targets);
        message = "wal.targets.<name>.files: file names must be unique within a target and not `wallpaper`.";
      }
      {
        assertion = lib.all (f: safePath f.path && safePath f.src) allFiles;
        message = "wal.targets.<name>.files: relative paths without spaces, '=' or '..'.";
      }
    ];
    # force: these paths used to be plain links made by activation scripts (the old walLinks).
    xdg.configFile =
      lib.listToAttrs (
        map (f: {
          name = f.path;
          value = {
            force = true;
            source = config.lib.file.mkOutOfStoreSymlink (
              if f.mode == "off" then "${walCache}/${f.src}" else copyOf f.name f.path
            );
          };
        }) allFiles
      )
      // {
        "wal/targets.sh".source = targetsFile;
      };
    # Seed missing copies from the global cache, so a new link never dangles.
    # wal.sh keeps them current afterwards; existing copies (maybe pinned) are left alone.
    home.activation.walTargetFiles = lib.hm.dag.entryAfter [ "writeBoundary" ] (
      lib.concatMapStrings (
        f:
        lib.optionalString (f.mode != "off") ''
          if [ ! -e "${copyOf f.name f.path}" ] && [ -f "${walCache}/${f.src}" ]; then
            run mkdir -p "${dirOf (copyOf f.name f.path)}"
            run cp "${walCache}/${f.src}" "${copyOf f.name f.path}"
          fi
        ''
      ) allFiles
    );
    home.packages = lib.concatMap (t: t.packages) (builtins.attrValues active);
  };
}
