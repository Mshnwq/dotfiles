# programs/hypr/apps.nix
# Which config/hypr/apps/<name>.lua to load: binds and rules of optional apps. The files are
# live (stowed, hot reload); only the list goes into the generated hyprland.lua.
# New app: add <name>.lua there (git add -N) and a line here. The build fails if one is missing.
{ config, lib }:
let
  inherit (config) programs;
  nixpak = config.nixpak or { };
  # For modules without an option of their own: is the package installed?
  installed = lib.genAttrs (map lib.getName config.home.packages) (_: true);
  has = name: installed ? ${name};

  apps = {
    aerc = programs.aerc.enable or false;
    anki = has "anki";
    buku = has "buku";
    daw = has "pulsemixer"; # and qpwgraph
    dolphin = config.qt-theme.dolphin.enable or false;
    firefox = programs.firefox.enable or false;
    gtt = has "gtt";
    infra = has "k9s"; # and lazydocker
    kcaster = config.hypr.kcaster.enable;
    keepassxc = has "keepassxc";
    ktailctl = nixpak.ktailctl.enable or false;
    lmms = has "lmms";
    mpv = programs.mpv.enable or false;
    music = programs.rmpc.enable or false; # and cava, mpd
    neovim = programs.nvchad.enable or false;
    news = programs.newsboat.enable or false;
    obsidian = programs.obsidian.enable or false;
    qbittorrent = nixpak.qbittorrent.enable or false;
    radio-atlas = has "radio-atlas";
    telegram = nixpak.telegram.enable or false;
    vesktop = nixpak.vesktop.enable or false;
    woomer = config.hypr.woomer.enable;
    zapzap = programs.zapzap.enable or false;
  };

  files = map (lib.removeSuffix ".lua") (
    builtins.filter (lib.hasSuffix ".lua") (
      builtins.attrNames (builtins.readDir ../../../hypr/apps)
    )
  );
  names = builtins.attrNames apps;
in
{
  enabled = builtins.filter (name: apps.${name}) names;
  assertions = [
    {
      assertion = lib.subtractLists files names == [ ];
      message = "programs/hypr/apps.nix: no config/hypr/apps/<name>.lua (or not tracked, git add -N) for: ${toString (lib.subtractLists files names)}";
    }
    {
      assertion = lib.subtractLists names files == [ ];
      message = "config/hypr/apps: no line in programs/hypr/apps.nix for: ${toString (lib.subtractLists names files)}";
    }
  ];
}
