# programs/distrobox.nix
#
# distrobox, entirely in Nix. It came with the Bazzite base, and the move to
# fedora-bootc dropped it. The inverse of programs/waydroid.nix: distrobox is
# POSIX shell scripts with no daemon, no system unit, no setuid and no root. It
# only drives podman, and everything that needs root is already in the image:
# podman 6.2, crun, conmon, netavark, passt, fuse-overlayfs, newuidmap and
# newgidmap (file capabilities, not setuid: `ls -l` shows no s bit, check with
# getcap), and /etc/subuid and /etc/subgid for the user. `podman info`
# reports rootless.
#
# THE IMAGE'S PODMAN, NOT pkgs.podman. ~/.local/share/containers holds real
# work (4 GB of images, including the bootc build images), and /usr/bin/podman
# is the one that matches /etc/containers and the SELinux policy. Two podman
# versions sharing one graphroot invite storage migrations for nothing. The
# assertion below stops pkgs.podman from being added to home.packages.
#
# HOW PODMAN IS PICKED. container_manager only accepts a name (podman, docker,
# lilipod, autodetect). A path such as "/usr/bin/podman" is rejected with
# "Invalid input" (distrobox-create, `case "${container_manager}"`). So it is
# set to the name, which resolves on PATH to /usr/bin/podman: the nixpkgs
# wrapper adds only grep (and wget for distrobox-generate-entry), never podman.
#
# THE PACKAGE'S OWN CONFIG. nixpkgs ships share/distrobox/distrobox.conf with
# container_additional_volumes="/nix:/nix", and distrobox reads it first. It
# matters: $HOME is shared with every box, and the zsh config and
# ~/.nix-profile in it point into /nix/store. Don't set
# container_additional_volumes below without keeping /nix:/nix.
#
# SELinux is enforcing and needs nothing: distrobox runs its containers with
# --security-opt label=disable.
#
# Usage:
#   distrobox create -n dev          # fedora:45 unless -i says otherwise
#   distrobox enter dev
#   distrobox-export --app <name>    # inside a box: put its launcher on the host
#
# distrobox.vpnbox: a minimal Arch box whose ONLY network path is a Tailscale
# exit node, with Firefox in it. Design, measurements and every gotcha are in
# DISTROBOX.md (section numbers below point there).
#
#   (distrobox { vpnbox.enable = true; })  # in user.nix
#   vpnbox firefox [url]    # create if needed, bring the VPN up, open Firefox
#   vpnbox up|down|status|shell|rm
# plus a "Firefox (VPN)" desktop entry (and an optional which-key entry) that
# run `vpnbox firefox`.
#
# NOTHING IS CREATED AT SWITCH TIME. Activation only installs the scripts, the
# desktop entry and the sops secrets; the box is created on the first
# `vpnbox firefox` (a few minutes, 2+ GB). A switch stays fast and offline.
#
# HOW THE ISOLATION WORKS
#  - `--unshare-netns`: the box has its own network namespace, so its own
#    tailscaled (a separate node on the tailnet) only moves the box's routes.
#  - `--home`: its own $HOME, so Firefox has an empty profile (no real cookies).
#  - Firefox is Wayland-only (an X11 abstract socket would not cross the netns).
#
# WHAT DISTROBOX GETS WRONG HERE, AND WHAT THE SETUP SCRIPT UNDOES (9.2, 9.4)
#  - It shares the host's /sys: tailscaled can't see its own tun device. Fix:
#    a distinct tun name (vpnbox0) and a fresh sysfs mount in the box.
#  - It shares /run, so `tailscale` talks to the HOST's daemon. Fix: a private
#    socket in the box's own state dir, passed to every command.
#  - It shares the host's systemd-resolved socket and nsswitch tries it first,
#    so DNS went to the host's resolver, bypassing the tunnel. Fix: drop
#    `resolve` from nsswitch, hide the socket, use Tailscale DNS.
#  - distrobox 1.8.2.5 builds `:ro:rslave` for the read-only /sysroot, which
#    podman 6 rejects. Fix: create from `distrobox create --dry-run` with the
#    separator corrected.
#  - pasta gives the box a normal route to the real network, so if tailscaled
#    dies the real IP leaks. Fix (killSwitch): an nftables output policy of
#    drop except lo, the tunnel and tailscaled's own fwmark (0x80000).
#
# SECRETS (sops, in primary.yaml AND dummy.yaml: a key missing from the active
# file breaks every secret)
#  - vpnbox-authkey    pre-authorized, one-off auth key. Only read while the
#                      node is not logged in; may stay empty afterwards.
#  - vpnbox-exit-node  the exit node's Tailscale IP (a name does not resolve
#                      while tailscaled is starting). `exitNode` overrides it.
#
# MIGRATING THE TRIAL BOX (named vpn-firefox): either `distrobox rm -f
# vpn-firefox`, or keep its Tailscale identity by moving its state:
#   mv ~/.local/state/vpn-firefox ~/.local/state/vpnbox
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.distrobox.vpnbox;

  # Not tailscale0: the box sees the host's /sys, where the host owns that name.
  tun = "vpnbox0";
  sock = "/var/lib/tailscale/tailscaled.sock";

  # zsh/distrobox.nix: the prompt indicator and the box's own zshrc.
  indicator = config.zsh.distroboxIndicator.enable or false;

  boxPackages = cfg.packages ++ lib.optional cfg.killSwitch "nftables" ++ cfg.extraPackages;

  # Runs as root INSIDE the box (via sudo), every time `vpnbox` starts it.
  # Idempotent. /nix is mounted in the box, so this store path is runnable there;
  # the tools it calls are the box's own.
  setup = pkgs.writeShellScript "${cfg.name}-setup" ''
    set -euo pipefail
    export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin
    key_file=$1
    exit_file=$2
    ts() { tailscale --socket=${sock} "$@"; }

    # The box shares the host's /sys and its systemd-resolved socket; undo both.
    if [ "$(awk '$5 == "/sys"' /proc/self/mountinfo | wc -l)" -lt 2 ]; then
      mount -t sysfs sysfs /sys
    fi
    if [ -d /run/systemd/resolve ] && [ ! -e /run/systemd/resolve/.${cfg.name} ]; then
      mount -t tmpfs tmpfs /run/systemd/resolve
      touch /run/systemd/resolve/.${cfg.name}
    fi
    sed -i 's/^hosts:.*/hosts: files myhostname dns/' /etc/nsswitch.conf
    ${lib.optionalString indicator ''
      # distrobox forwards your ZDOTDIR, so the box's own zsh would read your
      # host zshrc instead of ~/.zshrc. /etc/zsh/zshenv is read before ZDOTDIR is used.
      grep -qs ZDOTDIR /etc/zsh/zshenv || echo 'ZDOTDIR=$HOME' >> /etc/zsh/zshenv
    ''}

    ${lib.optionalString cfg.killSwitch ''
      # Kill switch: if tailscaled dies the route falls back to the real
      # interface, so only loopback, the tunnel and tailscaled's own (fwmark
      # 0x80000) sockets may send.
      nft -f - <<'NFT'
      table inet ${cfg.name}_ks
      delete table inet ${cfg.name}_ks
      table inet ${cfg.name}_ks {
        chain out {
          type filter hook output priority 0; policy drop;
          oifname "lo" accept
          oifname "${tun}" accept
          meta mark & 0xff0000 == 0x80000 accept
        }
      }
      NFT
    ''}

    running() {
      local p
      for p in $(pgrep -x tailscaled || true); do
        if tr '\0' ' ' < /proc/"$p"/cmdline | grep -q -- "--tun=${tun}"; then return 0; fi
      done
      return 1
    }
    if ! running; then
      mkdir -p /var/lib/tailscale
      setsid nohup tailscaled --tun=${tun} --state=/var/lib/tailscale/tailscaled.state \
        --socket=${sock} > /var/log/tailscaled.log 2>&1 < /dev/null &
    fi

    out=
    for _ in $(seq 40); do
      out=$(ts status 2>&1 || true)
      case $out in
        *"failed to connect"* | *"not running"*) sleep 1 ;;
        *) break ;;
      esac
    done

    exit_node=$(< "$exit_file")
    if [ -z "$exit_node" ]; then
      echo "${cfg.name}: the exit node is empty (secret ${cfg.exitNodeSecret} / exitNode option)" >&2
      exit 3
    fi
    case $out in
      *"Logged out"* | *"NeedsLogin"* | *"Log in at"*)
        if [ ! -s "$key_file" ]; then
          echo "${cfg.name}: not logged in and the sops auth key ${cfg.authKeySecret} is empty" >&2
          exit 3
        fi
        ts up --auth-key=file:"$key_file" --hostname=${cfg.hostname} --accept-dns=true --timeout=60s
        ;;
    esac
    ts set --hostname=${cfg.hostname} --accept-dns=true --exit-node="$exit_node"

    # Gate: do not report ready until the exit node is in use AND the default
    # route is the tunnel.
    for _ in $(seq 30); do
      if ts status 2>/dev/null | grep -qE '(active|idle); exit node' \
        && ip route get 1.1.1.1 | grep -q "dev ${tun}"; then
        echo "${cfg.name}: exit node active"
        exit 0
      fi
      sleep 1
    done
    echo "${cfg.name}: exit node not active after 30 s" >&2
    exit 4
  '';

  # On the host: `vpnbox <command>`.
  cli = pkgs.writeShellScriptBin cfg.name ''
    set -euo pipefail
    export PATH=${
      lib.makeBinPath [
        pkgs.distrobox
        pkgs.coreutils
        pkgs.gnused
        pkgs.libnotify
      ]
    }:/usr/bin:$PATH
    name=${cfg.name}
    image=${lib.escapeShellArg cfg.image}
    box_home=${lib.escapeShellArg cfg.homeDir}
    state_dir=${lib.escapeShellArg cfg.stateDir}

    say() { notify-send -a "$name" "$name" "$1" 2> /dev/null || true; echo "$name: $1" >&2; }

    # A host path as the box sees it: /run/user is mounted at the same place,
    # everything else under /run/host.
    real() {
      local p
      p=$(readlink -f "$1")
      case $p in
        /run/user/*) echo "$p" ;;
        *) echo "/run/host$p" ;;
      esac
    }

    create() {
      local cmd
      mkdir -p "$state_dir/tailscale" "$box_home"
      podman image exists "$image" || podman pull "$image"
      # distrobox 1.8.2.5 builds `ro:rslave` for the read-only /sysroot, which
      # podman 6 rejects: print the podman command and fix the separator.
      cmd=$(distrobox create --yes --no-entry --name "$name" --image "$image" \
        --hostname ${cfg.hostname} --home "$box_home" --unshare-netns \
        --volume "$state_dir/tailscale:/var/lib/tailscale" \
        --additional-packages ${lib.escapeShellArg (lib.concatStringsSep " " boxPackages)} \
        --dry-run | sed 's/:ro:rslave/:ro,rslave/' | tr '\n' ' ')
      eval "$cmd"
    }

    up() {
      if ! podman container exists "$name"; then
        say "creating the box (first run installs packages: a few minutes)"
        create || return 1
      fi
      ${lib.optionalString indicator ''
        # The box has its own $HOME, so zsh would run its first-run wizard and
        # your zshrc does not work there: link the minimal one (zsh/distrobox.nix).
        ln -sfn ${config.zsh.distroboxIndicator.boxRc} "$box_home/.zshrc"
      ''}
      distrobox enter --no-workdir "$name" -- true || return 1
      distrobox enter --no-workdir "$name" -- sudo ${setup} \
        "$(real ${config.sops.secrets.${cfg.authKeySecret}.path})" \
        "$(real ${exitFile})" || return 1
    }

    cmd=firefox
    if [ $# -gt 0 ]; then cmd=$1; shift; fi
    case $cmd in
      firefox)
        up || { say "could not bring the VPN up, not starting Firefox"; exit 1; }
        exec distrobox enter --no-workdir "$name" -- env MOZ_ENABLE_WAYLAND=1 firefox "$@"
        ;;
      up) up ;;
      down) podman stop "$name" ;;
      status)
        podman ps -a --filter "name=^$name\$" --format '{{.Names}}: {{.Status}}'
        distrobox enter --no-workdir "$name" -- sh -c 'sudo tailscale --socket=${sock} status 2>&1 | head -4; echo "public IPv4: $(curl -4 -s --max-time 10 https://ifconfig.me)"'
        ;;
      shell)
        up
        ${
          if indicator then
            # The box's own zsh with ZDOTDIR unset: a plain `enter` runs the
            # `zsh` on PATH (your Nix one) with your forwarded ZDOTDIR.
            ''exec distrobox enter --no-workdir "$name" -- env -u ZDOTDIR /usr/sbin/zsh -l''
          else
            ''exec distrobox enter --no-workdir "$name"''
        }
        ;;
      rm) podman rm -f "$name" ;;
      *)
        echo "usage: $name [firefox [url]|up|down|status|shell|rm]" >&2
        exit 2
        ;;
    esac
  '';

  # The exit node comes from the `exitNode` option, else from the sops secret.
  exitFile =
    if cfg.exitNode != null then
      pkgs.writeText "${cfg.name}-exit-node" cfg.exitNode
    else
      config.sops.secrets.${cfg.exitNodeSecret}.path;
in
# user.nix passes the distrobox.* options: (distrobox { ... })
settings: {
  imports = [ { distrobox = settings; } ];

  options.distrobox.vpnbox = {
    enable = lib.mkEnableOption "the vpnbox Arch container: Firefox behind its own Tailscale exit node";

    name = lib.mkOption {
      type = lib.types.str;
      default = "vpnbox";
      description = "Container name, and the name of the command and desktop entry.";
    };
    hostname = lib.mkOption {
      type = lib.types.str;
      default = cfg.name;
      defaultText = lib.literalExpression "config.distrobox.vpnbox.name";
      description = "Container hostname, and the node's name on the tailnet.";
    };
    image = lib.mkOption {
      type = lib.types.str;
      default = "docker.io/library/archlinux:base";
      description = "Base image. Pin by digest (`…@sha256:…`) for a reproducible box.";
    };
    packages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "firefox"
        "tailscale"
        "noto-fonts"
        "ttf-dejavu"
      ];
      description = "Arch packages installed on first start. nftables is added by killSwitch.";
    };
    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "noto-fonts-emoji" ];
      description = "More Arch packages (fonts: the box does not see your host fonts).";
    };

    authKeySecret = lib.mkOption {
      type = lib.types.str;
      default = "vpnbox-authkey";
      description = ''
        sops secret holding a pre-authorized Tailscale auth key. Only read while
        the node is logged out; after the first login it may be empty.
      '';
    };
    exitNodeSecret = lib.mkOption {
      type = lib.types.str;
      default = "vpnbox-exit-node";
      description = "sops secret holding the exit node's Tailscale IP. Unused when `exitNode` is set.";
    };
    exitNode = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "100.64.0.7";
      description = ''
        Exit node (Tailscale IP) as a literal, overriding the sops secret. It
        ends up in the Nix store, so prefer the secret for anything private.
      '';
    };

    killSwitch = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Drop everything that is not loopback, the tunnel or tailscaled's own
        traffic. Without it the real IP leaks whenever tailscaled stops.
      '';
    };
    homeDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.xdg.dataHome}/distrobox/${cfg.name}";
      defaultText = lib.literalExpression ''"''${config.xdg.dataHome}/distrobox/''${name}"'';
      description = "The box's own $HOME (separate from yours: an empty Firefox profile).";
    };
    stateDir = lib.mkOption {
      type = lib.types.str;
      default = "${config.xdg.stateHome}/${cfg.name}";
      defaultText = lib.literalExpression ''"''${config.xdg.stateHome}/''${name}"'';
      description = "Holds tailscale/, the node's identity. Keep it, or each re-create registers a new node.";
    };

    desktopEntry = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install a \"Firefox (VPN)\" launcher that runs `vpnbox firefox`.";
    };
    whichKey = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "v";
      description = "Key for a which-key entry that opens Firefox (needs programs.which-key).";
    };
  };

  config = lib.mkMerge [
    {
      home.packages = [
        pkgs.distrobox
        # GUI for the boxes. Not sandboxed: it exists to run distrobox and podman
        # on the host, so a sandbox would have to let it out again.
        pkgs.distroshelf
      ];

      # Read after the package's config, so this only adds keys to it.
      xdg.configFile."distrobox/distrobox.conf".text = ''
        container_manager="podman"
        # Matches the host release, and is already pulled.
        container_image_default="registry.fedoraproject.org/fedora:45"
      '';

      assertions = [
        {
          assertion = !lib.any (p: lib.getName p == "podman") config.home.packages;
          message = ''
            programs/distrobox.nix: pkgs.podman is in home.packages. Use the image's
            /usr/bin/podman: a second podman would share ~/.local/share/containers
            with it.
          '';
        }
      ];
    }

    (lib.mkIf cfg.enable {
      home.packages = [ cli ];

      sops.secrets = {
        ${cfg.authKeySecret} = { };
      }
      // lib.optionalAttrs (cfg.exitNode == null) {
        ${cfg.exitNodeSecret} = { };
      };

      xdg.desktopEntries."${cfg.name}-firefox" = lib.mkIf cfg.desktopEntry {
        name = "Firefox (VPN)";
        genericName = "Web Browser";
        comment = "Firefox in its own container, behind a Tailscale exit node";
        exec = "${cli}/bin/${cfg.name} firefox %U";
        icon = "firefox";
        terminal = false;
        categories = [
          "Network"
          "WebBrowser"
        ];
      };

      programs.which-key.entries = lib.mkIf (cfg.whichKey != null) [
        {
          key = cfg.whichKey;
          desc = "Firefox (VPN)";
          cmd = "${cli}/bin/${cfg.name} firefox";
        }
      ];
    })
  ];
}
