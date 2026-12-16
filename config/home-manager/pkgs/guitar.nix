# pkgs/guitar.nix
# Upstream's prebuilt Linux binary (GitHub release asset) instead of compiling
# the Rust crate: its release profile is lto=fat, which is slow and memory-hungry
# on this machine. The asset is a single dynamically linked ELF (libssl.so.3,
# libcrypto.so.3, libz, libgcc_s), so autoPatchelfHook rewires it to the store.
{
  pkgs,
  ...
}:
let
  version = "1.0.4";
in
pkgs.stdenv.mkDerivation {
  pname = "guitar";
  inherit version;

  src = pkgs.fetchurl {
    url = "https://github.com/asinglebit/guitar/releases/download/v${version}/guitar-linux";
    # the digest GitHub lists for the asset (sha256:6489f6af...), verified on download
    hash = "sha256-ZIn2r2z6s10g8xLfGvGhs3ImJfsPZLcPFezrShoS7K8=";
  };

  dontUnpack = true;

  nativeBuildInputs = [ pkgs.autoPatchelfHook ];
  buildInputs = [
    pkgs.openssl
    pkgs.zlib
    pkgs.stdenv.cc.cc.lib # libgcc_s
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/guitar
    runHook postInstall
  '';

  meta = {
    description = "Terminal based git interface (upstream prebuilt binary)";
    homepage = "https://github.com/asinglebit/guitar";
    license = pkgs.lib.licenses.gpl3Only;
    mainProgram = "guitar";
    platforms = [ "x86_64-linux" ];
  };
}
