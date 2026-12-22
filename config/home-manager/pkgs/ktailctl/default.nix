# pkgs/ktailctl/default.nix
# KTailctl (Tailscale GUI) from its GitHub releases, ahead of nixpkgs (0.22.4 in our
# channel on 2026-12-23). Used by ../ktailctl-sandboxed.nix.
#
# Built in CI and served from mshnwq.cachix.org; listed in ../packages.nix. The compiler, Go,
# Qt and KDE libraries come from the pinned `nixpkgs-ktailctl` input, because our own nixpkgs
# drifts with the gitignored flake.lock.
#
# To update: change version, set both hashes to lib.fakeHash, build, copy the real ones in. If
# it needs newer libraries, move the rev of nixpkgs-ktailctl in flake.nix. Once our nixpkgs has
# the version you want, delete this directory and use pkgs.ktailctl.
{ inputs, system }:
let
  pkgs = inputs.nixpkgs-ktailctl.legacyPackages.${system};
in
pkgs.ktailctl.overrideAttrs (
  old:
  let
    version = "0.23.1";
    src = pkgs.fetchFromGitHub {
      owner = "f-koehler";
      repo = "KTailctl";
      tag = "v${version}";
      hash = "sha256-kW3T8MCIYUF75zjvXF3FEH9IOL6CQF5r7UMtpqeBuR4=";
    };
    goModules = pkgs.fetchGoModules {
      pname = "ktailctl-go-wrapper";
      inherit src version;
      modRoot = "src/tailscale/wrapper";
      hash = "sha256-XfO1NUS9AIX02t+s150tHIC0N/NcOE7t4IVGmW2tdnc=";
    };
  in
  {
    inherit version src goModules;
    # New dependency in 0.23.
    buildInputs = old.buildInputs ++ [ pkgs.kdePackages.threadweaver ];
    postPatch = ''
      cp -r --reflink=auto ${goModules} src/tailscale/wrapper/vendor
    '';
    # For the sandbox: the GPU driver and Qt theme plugins have to match this build's
    # glibc and Qt. passthru does not change the store path.
    passthru = (old.passthru or { }) // {
      inherit (pkgs) mesa kdePackages;
    };
  }
)
