# pkgs/wal-telegram.nix
#
# Telegram palette from the pywal colours. Replaces the curl of the upstream
# master branch into ~/.local/bin that programs/pywal.nix used to do.
# Used by the telegram wal target in programs/nixpak/telegram.nix.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  coreutils,
  file,
  gawk,
  gnugrep,
  gnused,
  imagemagick,
  util-linux,
  xrandr,
  zip,
}:
stdenvNoCC.mkDerivation {
  pname = "wal-telegram";
  version = "0-unstable-538ef13";

  src = fetchFromGitHub {
    owner = "guillaumeboehm";
    repo = "wal-telegram";
    rev = "538ef13fc89d6e3b9c656822b22b80120ea3307d";
    hash = "sha256-kx7apwVylrzDkV1dzbOsu092d/8en11JVKxDq2m7otU=";
  };

  nativeBuildInputs = [ makeWrapper ];

  dontBuild = true;

  # The script finds colors.wt-constants next to $0; the wrapper's exec -a
  # would point that at bin/, so hard-code the share dir instead.
  installPhase = ''
    runHook preInstall
    install -Dm755 wal-telegram "$out/libexec/wal-telegram"
    install -Dm644 colors.wt-constants "$out/share/wal-telegram/colors.wt-constants"
    substituteInPlace "$out/libexec/wal-telegram" \
      --replace-fail 'script_dir=$(readlink -f ''${0} | sed "s#/$(basename ''${0})##")' \
                     "script_dir=$out/share/wal-telegram"
    makeWrapper "$out/libexec/wal-telegram" "$out/bin/wal-telegram" \
      --prefix PATH : ${
        lib.makeBinPath [
          coreutils
          file
          gawk
          gnugrep
          gnused
          imagemagick
          util-linux # getopt
          xrandr
          zip
        ]
      }
    runHook postInstall
  '';

  meta = {
    description = "Generate Telegram themes from pywal colours";
    homepage = "https://github.com/guillaumeboehm/wal-telegram";
    license = lib.licenses.mit;
    mainProgram = "wal-telegram";
  };
}
