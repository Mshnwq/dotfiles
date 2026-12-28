# programs/tailscale.nix
#
# Tailscale from its own nixpkgs pin (`tack update vpn`), so a security fix does not wait
# for the OS image or for the rest of nixpkgs. Nothing else updates it.
#
# tailscaled needs root and home-manager only manages user units, so activation uses sudo to
# install a system unit. The unit runs a profile only root can change
# (/nix/var/nix/profiles/tailscale), never ~/.nix-profile.
#
# The login stays in /var/lib/tailscale. Once per machine:
#   sudo tailscale up --operator=$USER
{
  config,
  pkgs,
  ...
}:
let
  pins = import ../.tack { };
  tailscale =
    (import pins.tailscale-nixpkgs { inherit (pkgs.stdenv.hostPlatform) system; }).tailscale;

  profile = "/nix/var/nix/profiles/tailscale";

  # Through env (bin_t), which moves the service to unconfined_service_t: SELinux does not
  # let systemd execute a new store path (default_t) itself.
  tailscaled = "/usr/bin/env ${profile}/bin/tailscaled";

  # Fedora's unit, with the binary from the profile. TS_DEBUG_MTU: the k3s cluster's proxy
  # pods drop packets of the default 1280 (check with `ip link show tailscale0`).
  unit = pkgs.writeText "tailscaled.service" ''
    # Written by home-manager (programs/tailscale.nix): edits are overwritten.
    [Unit]
    Description=Tailscale node agent
    Documentation=https://tailscale.com/kb/
    RequiresMountsFor=/nix/store /nix/var/nix/profiles
    Wants=network-pre.target
    After=network-pre.target NetworkManager.service systemd-resolved.service wpa_supplicant.service

    [Service]
    Environment="TS_DEBUG_FIREWALL_MODE=auto"
    Environment="TS_DEBUG_MTU=1200"
    ExecStart=${tailscaled} --state=/var/lib/tailscale/tailscaled.state --socket=/run/tailscale/tailscaled.sock --port=41641
    ExecStopPost=${tailscaled} --cleanup
    Restart=on-failure
    RuntimeDirectory=tailscale
    RuntimeDirectoryMode=0755
    StateDirectory=tailscale
    StateDirectoryMode=0700
    CacheDirectory=tailscale
    CacheDirectoryMode=0750
    Type=notify

    [Install]
    WantedBy=multi-user.target
  '';
in
{
  home.packages = [ tailscale ];

  home.activation.tailscaled = config.lib.dag.entryAfter [ "writeBoundary" ] ''
    if ! /usr/bin/sudo -n true 2>/dev/null; then
      echo "tailscaled: not installed or updated, sudo needs a password" >&2
    # Started by systemd, as the unit does it: an SELinux refusal shows here, before the
    # running daemon is touched.
    elif [ ! -v DRY_RUN ] && ! /usr/bin/sudo -n /usr/bin/systemd-run --wait --pipe --quiet \
        /usr/bin/env ${tailscale}/bin/tailscaled --version >/dev/null; then
      echo "tailscaled: not installed or updated, systemd cannot run ${tailscale}" >&2
    else
      changed=
      if [ "$(readlink -f ${profile} 2>/dev/null)" != ${tailscale} ]; then
        run /usr/bin/sudo -n /nix/var/nix/profiles/default/bin/nix-env --profile ${profile} --set ${tailscale}
        changed=1
      fi
      # A copy, not a link: SELinux does not let systemd load a unit from /nix.
      if ! cmp -s ${unit} /etc/systemd/system/tailscaled.service; then
        run /usr/bin/sudo -n install -m 0644 ${unit} /etc/systemd/system/tailscaled.service
        run /usr/bin/sudo -n /usr/bin/systemctl daemon-reload
        changed=1
      fi
      if ! /usr/bin/systemctl is-enabled --quiet tailscaled; then
        run /usr/bin/sudo -n /usr/bin/systemctl enable tailscaled
      fi
      if [ -n "$changed" ] || ! /usr/bin/systemctl is-active --quiet tailscaled; then
        # A failure must not stop the rest of the activation.
        run /usr/bin/sudo -n /usr/bin/systemctl restart tailscaled \
          || echo "tailscaled: failed to start, see journalctl -u tailscaled" >&2
      fi
      # tailscaled cannot replace a binary in the Nix store.
      run ${tailscale}/bin/tailscale set --auto-update=false \
        || echo "tailscaled: could not turn off auto-update" >&2
    fi
  '';
}
