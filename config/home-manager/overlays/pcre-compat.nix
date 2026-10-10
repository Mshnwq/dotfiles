# overlays/pcre-compat.nix
# nixpkgs removed PCRE1 (EOL since 2015). nixGL's nixGL.nix still takes a `pcre` argument and
# calls ${pcre}/bin/pcregrep in its checkPhase, so evaluating any nixGL package against a
# nixpkgs newer than ~2026-10 dies with "'pcre' has been removed".
# Provide a drop-in that exposes pcre2 under the old binary name. Verified: pcre2grep accepts
# the exact `-o0 '/nix/store/.*?/[^ ":]+'` invocation nixGL uses.
# Delete this once nixGL stops referencing pcre.
final: prev: {
  pcre = prev.symlinkJoin {
    name = "pcre-pcregrep-compat";
    paths = [ prev.pcre2.bin prev.pcre2.out ];
    postBuild = ''
      ln -s ${prev.pcre2.bin}/bin/pcre2grep $out/bin/pcregrep
    '';
  };
}
