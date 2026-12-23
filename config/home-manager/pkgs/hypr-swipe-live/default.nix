# pkgs/hypr-swipe-live/default.nix
# Hyprland plugin: 3-finger workspace swipe with a live preview that wraps (see main.cpp).
# Built in CI and served from mshnwq.cachix.org; listed in ../packages.nix. Keep it a
# function of inputs.hyprland and main.cpp only.
#
# Compiled against the headers of upstream Hyprland (hyprland.cachix.org). They also fit
# ../hyprland-patched, whose Aquamarine patch leaves the ABI alone. A plugin only loads into
# the Hyprland it was built for, so it follows the hyprland input on every bump.
{ inputs, system }:
let
  inherit (inputs.hyprland.packages.${system}) hyprland;
in
hyprland.stdenv.mkDerivation {
  pname = "hypr-swipe-live";
  inherit (hyprland) version;

  src = ./main.cpp;
  dontUnpack = true;

  nativeBuildInputs = [ inputs.hyprland.inputs.nixpkgs.legacyPackages.${system}.pkg-config ];
  buildInputs = [ hyprland.dev ] ++ hyprland.buildInputs;

  # -fno-gnu-unique: without it dlclose() never really unloads the plugin.
  buildPhase = ''
    runHook preBuild
    $CXX -std=c++26 -O2 -shared -fPIC -fno-gnu-unique -Wall \
      $(pkg-config --cflags hyprland) "$src" -o swipe-live.so
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 swipe-live.so "$out/lib/swipe-live.so"
    runHook postInstall
  '';

  meta.description = "Hyprland plugin: live, wrapping workspace swipe";
}
