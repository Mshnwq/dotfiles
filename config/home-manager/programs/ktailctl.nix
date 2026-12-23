# programs/ktailctl.nix
#
# KTailctl, a Tailscale GUI, in a NixPak sandbox; pkgs/ktailctl-sandboxed.nix lists what
# it can reach. tailscaled itself comes from the OS image. Once per machine, so that
# neither KTailctl nor Taildrop needs root:
#   sudo systemctl enable --now tailscaled
#   sudo tailscale set --operator=$USER
#
# Taildrop (files sent from your other devices): KTailctl only has it planned, so a user
# service collects them into ktailctl.taildrop.directory.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.ktailctl.taildrop;
in
{
  options.ktailctl.taildrop = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Save files received through Taildrop as they arrive.";
    };
    directory = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/Downloads/Taildrop";
      description = "Where received files go.";
    };
  };

  config = {
    home.packages = [ pkgs.ktailctl-sandboxed ];

    systemd.user.services.taildrop = lib.mkIf cfg.enable {
      Unit.Description = "Save Taildrop files to ${cfg.directory}";
      Service = {
        ExecStartPre = ''/usr/bin/mkdir -p "${cfg.directory}"'';
        # The image's tailscale: same version as its tailscaled. Waits quietly while
        # tailscaled is stopped; a missing operator setting shows up in the journal.
        ExecStart = pkgs.writeShellScript "taildrop" ''
          until [ -S /run/tailscale/tailscaled.sock ]; do /usr/bin/sleep 30; done
          exec /usr/bin/tailscale file get --loop --conflict=rename "$1"
        '' + '' "${cfg.directory}"'';
        Restart = "always";
        RestartSec = 60;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
