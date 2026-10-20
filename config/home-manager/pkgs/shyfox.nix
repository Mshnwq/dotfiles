# pkgs/shyfox.nix
{ stdenv, fetchFromGitHub }:
stdenv.mkDerivation {
  pname = "shyfox";
  version = "250e8ef";
  src = fetchFromGitHub {
    owner = "mshnwq";
    repo = "shyfox";
    rev = "250e8efbf446c3d242487bc38c4a768f2c5be812";
    hash = "sha256-oJDZN6dSOHEjLyVA9U8YkyjPO0xU37WV5gN5QO+1V8s=";
  };
  installPhase = ''
    mkdir $out
    cp -r $src -T $out
  '';
  # Firefox >= 156 (verified on 161.0) no longer sets `chromehidden=""` on #main-window;
  # the attribute is simply absent for a normal window. ShyFox gates its whole layout on
  # [chromehidden=""], so --top-margin / --left-margin collapse to 0 and the navbar
  # disappears. Rewrite the gate to "no chrome is hidden", which matches both the old
  # empty-string form and the new absent form.
  postFixup = ''
    find $out -name '*.css' -exec sed -i \
      's/\[chromehidden=""\]/:not([chromehidden]:not([chromehidden=""]))/g' {} +
    echo "patched chromehidden gates:"
    grep -rc 'not(\[chromehidden\]' $out --include='*.css' | grep -v ':0' || true
  '';
}
