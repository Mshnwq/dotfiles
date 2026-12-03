# lib/import-dir.nix
#
# `importDir'`, ported from spikespaz/bird-nix-lib (lib/scaffold.nix) so this
# flake no longer needs that input for one function.
#
#   importDir' <dir> <exclude>
#
# Returns an attrset with one entry per Nix "thing" in <dir>:
#   foo.nix               -> foo = import ./foo.nix
#   foo/default.nix       -> foo = import ./foo          (the dir is the module)
#   foo/ (no default.nix) -> foo = { ... }               (recursed, same rules)
#
# Skipped: hidden entries (leading "."), symlinks, anything that is neither a
# `.nix` file nor a directory with a `.nix` file somewhere below it, and any
# entry whose name is in <exclude>. <exclude> is a name, a list of names, or
# null, and it applies at every depth -- pass the caller's own filename so the
# directory's `default.nix` does not import itself.
#
# Values are lazy: nothing is imported until an attribute is used.
{ lib }:
let
  entry = dir: name: type: rec {
    inherit name;
    path = dir + "/${name}";
    isDir = type == "directory";
    isNixFile = type == "regular" && lib.hasSuffix ".nix" name;
    hasDefault = isDir && lib.pathIsRegularFile (path + "/default.nix");
    # Any `.nix` file at any depth below, hidden or not (as upstream).
    hasNixFiles = isDir && lib.any (e: e.isNixFile || e.hasNixFiles) (entries path);
    isNix = !lib.hasPrefix "." name && (isNixFile || hasNixFiles);
  };

  entries = dir: lib.mapAttrsToList (entry dir) (builtins.readDir dir);
in
{
  importDir' =
    dir: exclude:
    let
      excluded = if exclude == null then [ ] else lib.toList exclude;
      walk =
        dir:
        lib.listToAttrs (
          map (e: {
            name = if e.isNixFile then lib.removeSuffix ".nix" e.name else e.name;
            value = if e.isNixFile || e.hasDefault then import e.path else walk e.path;
          }) (lib.filter (e: e.isNix && !lib.elem e.name excluded) (entries dir))
        );
    in
    walk dir;
}
