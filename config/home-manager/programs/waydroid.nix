# programs/waydroid.nix
#
# Waydroid, the user half. The root half is in the NixBootc image.
#
# WHY NOT ALL IN NIX. A plain VM works without root because /dev/kvm is 0666
# and qemu has a per-user mode (qemu:///session). Waydroid
# has no per-user mode: `waydroid container start` runs as root, starts a
# privileged LXC container, mounts binderfs and the Android images, and builds
# the waydroid0 bridge with dnsmasq and NAT. home-manager manages user units
# only, so that part cannot live here.
#
# WHAT THE IMAGE PROVIDES (NixBootc, build_files/ and system_files/):
#   - Fedora's `waydroid` RPM, with waydroid-selinux (SELinux is enforcing),
#     lxc, dnsmasq and libgbinder. About 13 MiB.
#   - waydroid-container.service, installed but disabled. It needs no
#     enabling: the RPM's D-Bus service id.waydro.Container has
#     SystemdService=waydroid-container.service and any user may call it, so
#     `waydroid show-full-ui` starts it on demand.
#   - /usr/share/polkit-1/rules.d/50-waydroid-container.rules, which lets wheel
#     start/stop/restart that one unit without a password. Used below for
#     stopping the root daemon and for restarting a hung container. Without
#     it, lxpolkit asks for the password instead.
#   - `ujust setup-waydroid <init|configure|integration|reset> [VANILLA|GAPPS]`:
#     init downloads the Android images (run it first), configure adds Google
#     apps / ARM translation / widevine, integration turns on one window per
#     app (needs a running session), reset removes everything.
#
# DO NOT add pkgs.waydroid to home.packages. It would shadow /usr/bin/waydroid
# on PATH, and the image's copy is the one that matches its SELinux policy,
# its LXC and its D-Bus/systemd files.
#
# The kernel side is already in Fedora's kernel: CONFIG_ANDROID_BINDER_IPC_RUST=y
# with binderfs (`nodev binder` in /proc/filesystems). Known risk with the
# Rust driver: transactions over ~1 MB fail with ENOSPC and crash the
# container (github.com/waydroid/waydroid/issues/2422, open, reported on
# Arch-based kernels so far).
{ pkgs, ... }:
let
  unit = "waydroid-container.service";

  # Shared prelude: fail with a notification, not silently, when the image
  # half is missing or `ujust setup-waydroid` has not been run.
  checks = ''
    notify() { notify-send --app-name=Waydroid --icon=waydroid "$@"; }
    if [ ! -x /usr/bin/waydroid ]; then
      notify "Waydroid is not installed" \
        "It comes from the NixBootc image. Update to an image that has it."
      exit 1
    fi
    if [ ! -f /var/lib/waydroid/waydroid.cfg ]; then
      notify "Waydroid is not set up" "Run: ujust setup-waydroid init"
      exit 1
    fi
  '';

  # The host's systemctl and waydroid are used on purpose (inherited PATH and
  # /usr/bin): they talk to the host's systemd and are the image's Waydroid.
  waydroid-open = pkgs.writeShellApplication {
    name = "waydroid-open";
    runtimeInputs = [ pkgs.libnotify ];
    text = ''
      ${checks}
      # Starts the session; D-Bus activation starts the container if needed.
      exec /usr/bin/waydroid show-full-ui
    '';
  };

  waydroid-stop = pkgs.writeShellApplication {
    name = "waydroid-stop";
    runtimeInputs = [ pkgs.libnotify ];
    text = ''
      ${checks}
      # Stops Android. The root daemon would stay up, idle, so stop it too.
      /usr/bin/waydroid session stop || true
      systemctl stop ${unit}
      notify "Waydroid stopped"
    '';
  };

  waydroid-restart = pkgs.writeShellApplication {
    name = "waydroid-restart";
    runtimeInputs = [ pkgs.libnotify ];
    text = ''
      ${checks}
      # For a hung container. Open Waydroid again afterwards.
      /usr/bin/waydroid session stop || true
      systemctl restart ${unit}
      notify "Waydroid container restarted" "Open Waydroid again."
    '';
  };
in
{
  home.packages = [
    waydroid-open
    waydroid-stop
    waydroid-restart
  ];

  # Replaces the RPM's /usr/share/applications/Waydroid.desktop: XDG_DATA_HOME
  # comes before every XDG_DATA_DIRS entry. The RPM's entry runs
  # `waydroid first-launch`, which on Fedora tries an init without the OTA
  # URLs and fails; this one points at `ujust setup-waydroid` instead.
  # The per-app entries Waydroid writes (waydroid.<package>.desktop) are untouched.
  xdg.dataFile."applications/Waydroid.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Waydroid
    GenericName=Android Container
    Comment=Run Android apps in a containerized environment.
    Exec=${waydroid-open}/bin/waydroid-open
    Icon=waydroid
    Categories=X-WayDroid-App;Utility;
    Actions=stop;restart;

    [Desktop Action stop]
    Name=Stop Waydroid
    Exec=${waydroid-stop}/bin/waydroid-stop
    Icon=waydroid

    [Desktop Action restart]
    Name=Restart Waydroid container
    Exec=${waydroid-restart}/bin/waydroid-restart
    Icon=waydroid
  '';

  programs.which-key.entries = [
    {
      key = "w";
      desc = "Waydroid";
      submenu = [
        {
          key = "w";
          desc = "Open";
          cmd = "${waydroid-open}/bin/waydroid-open";
        }
        {
          key = "s";
          desc = "Stop";
          cmd = "${waydroid-stop}/bin/waydroid-stop";
        }
        {
          key = "r";
          desc = "Restart container";
          cmd = "${waydroid-restart}/bin/waydroid-restart";
        }
      ];
    }
  ];
}
