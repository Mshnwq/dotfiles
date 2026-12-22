# pkgs/shyfox.nix
{ stdenv, fetchFromGitHub }:
stdenv.mkDerivation {
  pname = "shyfox";
  version = "7448e7d";
  src = fetchFromGitHub {
    owner = "mshnwq";
    repo = "shyfox";
    rev = "7448e7d720deaa57da1fd9930a3a184b7fb9062d";
    hash = "sha256-cOIqqs4X3ervk+3HuhCDga9KWEUK9EXwiMDPfnvWPQc=";
  };
  installPhase = ''
    mkdir $out
    cp -r $src -T $out
  '';
}
