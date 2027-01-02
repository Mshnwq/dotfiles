# pkgs/workmux.nix
# workmux (github.com/raine/workmux): git worktrees + tmux windows for
# parallel agents. Not in nixpkgs. Upstream's flake builds from source (a long
# Rust compile on this machine); this takes the release's static-pie binary
# instead, plus the repo at the same tag for what `workmux setup` would write
# (the Claude hook list, the skills), so
# programs/claude/workmux.nix can declare them at the paths workmux checks.
#
# bin/workmux is a wrapper, not the binary:
# - `workmux update` is refused: it would replace the binary in place.
# - the status hooks (set-window-status, register-agent) exit quietly outside
#   tmux. Without $TMUX workmux falls back to the kitty backend, and kitty's
#   remote control is on here, so every Claude in a bare kitty
#   window would retitle kitty tabs.
#
# To update: bump version and both hashes.
{
  pkgs,
  lib,
  ...
}:
let
  version = "0.1.287";
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "workmux";
  inherit version;

  src = pkgs.fetchurl {
    url = "https://github.com/raine/workmux/releases/download/v${version}/workmux-linux-amd64.tar.gz";
    hash = "sha256-dZBd9cvyIhPWFVD8GALex/g2xcBP6i21p+LVqIUeS6I=";
  };
  sourceRoot = ".";

  # skills/, .claude-plugin/plugin.json
  passthru.repo = pkgs.fetchFromGitHub {
    owner = "raine";
    repo = "workmux";
    rev = "v${version}";
    hash = "sha256-cAmSuV4IiOLTPa3B+R3Sy2dMFpSZ5/f5ew4guTPR6vI=";
  };

  nativeBuildInputs = [ pkgs.installShellFiles ];

  installPhase = ''
    runHook preInstall
    install -Dm755 workmux $out/libexec/workmux
    mkdir -p $out/bin
    cat > $out/bin/workmux <<EOF
    #!${pkgs.runtimeShell}
    case "\''${1:-}" in
      update)
        echo "workmux: installed by home-manager (pkgs/workmux.nix); bump the version there instead" >&2
        exit 1 ;;
      set-window-status|register-agent)
        [ -n "\''${TMUX:-}" ] || exit 0 ;;
    esac
    exec $out/libexec/workmux "\$@"
    EOF
    chmod +x $out/bin/workmux

    export HOME=$TMPDIR WORKMUX_NO_UPDATE_CHECK=1
    installShellCompletion --cmd workmux \
      --bash <($out/libexec/workmux completions bash) \
      --fish <($out/libexec/workmux completions fish) \
      --zsh <($out/libexec/workmux completions zsh)
    runHook postInstall
  '';

  meta = {
    description = "git worktrees + tmux windows for parallel agents";
    homepage = "https://workmux.dev";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "workmux";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
