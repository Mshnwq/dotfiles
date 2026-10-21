# programs/virt.nix
#
# Virtualization entirely in user space.
#
# The OS image dropped the virt stack: 417 MB installed / ~188 MB compressed /
# 207 packages, the largest single item left in it. Nothing replaced it, so
# there is no qemu, no libvirt and -- importantly -- no UEFI firmware on the
# host at all (`/usr/share/edk2` and `/usr/share/OVMF` are both absent).
#
# WHY THIS WORKS WITHOUT ROOT. systemd's own udev rule in the base ships
#   /usr/lib/udev/rules.d/50-udev-default.rules
#     KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"
# so /dev/kvm is world read-write. Verified by opening it as uid 1000 while
# NOT a member of the kvm group -- the mode does the work, not the group.
# /dev/vhost-net and /dev/vhost-vsock are 0666 by the same rules, so virtio
# acceleration is available too.
#
# WHAT CANNOT WORK HERE. libvirtd as a *system* daemon: home-manager manages
# user units only and /usr is read-only, so there is nowhere to put a system
# unit. That means qemu:///system is unavailable, and with it the default
# virbr0 NAT network, bridged networking to the LAN, and system storage pools
# under /var/lib/libvirt. qemu:///session covers everything else; outbound
# guest networking comes from qemu's built-in user-mode stack or passt.
#
# /dev/net/tun is also 0666 here, which is necessary but not sufficient for
# bridged mode: TUNSETIFF still needs CAP_NET_ADMIN unless the tap device was
# pre-created, made persistent and chowned to the user by root.
args@{
  config,
  lib,
  pkgs,
  ...
}:
{
  home.packages = with pkgs; [
    # qemu_kvm is qemu.override { hostCpuOnly = true; } -- the x86_64 target
    # only. Plain `qemu` additionally builds every foreign target, which is
    # the same mass that 44-strip-base.sh removed from the image as
    # qemu-user-static.
    qemu_kvm

    # UEFI firmware. Required, not optional: the host has none, so
    # `--boot uefi` and qemu's pflash have nothing to load without this.
    # Files land at ${pkgs.OVMF.fd}/FV/OVMF_CODE.fd and OVMF_VARS.fd.
    OVMF

    # virsh and virt-install against qemu:///session. No systemd unit is
    # needed: libvirt auto-spawns virtqemud as the user on first connection.
    libvirt
    virt-manager
    virt-viewer

    # Unprivileged guest networking that is faster than slirp and needs no
    # CAP_NET_ADMIN -- it implements the TCP/IP stack in user space and talks
    # to qemu over a socket rather than a tap device.
    passt
  ];

  home.sessionVariables = {
    # Without this every virsh/virt-install/virt-manager invocation needs an
    # explicit --connect qemu:///session, and the default (qemu:///system)
    # fails confusingly: it reports a connection error rather than saying the
    # system daemon does not exist here.
    LIBVIRT_DEFAULT_URI = "qemu:///session";
  };

  # GL for the guest display. A bootc image's greeter is a TTY app and boots
  # fine on plain -vga std, but logging into Hyprland inside the guest needs
  # virtio-gpu with virgl: without it the guest falls back to simpledrm,
  # there is no GL-capable device, and Hyprland dies with
  #   gbm failed to create a device
  # On a non-NixOS host the Nix qemu cannot see the system GL stack, so the
  # host side needs nixGL exactly as Hyprland and mpv do.
  imports = [
    (lib.nixgl.mkNixGLWrapper {
      name = "Qemu";
      command = "qemu-system-x86_64";
      nixGLVariant = "nixGLIntel";
    })
  ];
}
