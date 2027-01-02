# overlays/fixes.nix
# Packages that do not build in nixpkgs-unstable. Each one says when it can go.
_final: prev: {
  # Its wheel is named `pywalfox`, so nixpkgs' metadata check does not find
  # `pywalfox-native`. Drop when nixpkgs fixes it.
  pywalfox-native = prev.pywalfox-native.overrideAttrs { dontCheckPythonMetadata = true; };

  # 26.10 reads BufferUnderRun as a field; libzen 0.4.42 made it a function.
  # Drop on the next libmediainfo: --replace-fail then breaks the build.
  libmediainfo = prev.libmediainfo.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace ../../../Source/MediaInfo/Video/File_Ffv1.cpp \
        --replace-fail 'BS->BufferUnderRun ||' 'BS->BufferUnderRun() ||'
    '';
  });
}
