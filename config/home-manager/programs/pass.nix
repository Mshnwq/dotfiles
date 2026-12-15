# programs/pass.nix
{
  lib,
  pkgs,
  config,
  inputs,
  ...
}:
let
  # KeePassXC also writes keepassxc.ini itself (KeeShare keys, generator length, ...),
  # so a home-manager link (programs.keepassxc.settings) would make it read-only and drop
  # those. These keys are merged into it at every switch instead (crudini --merge); every
  # other key stays as KeePassXC wrote it. ConfigVersion is left to KeePassXC: forcing it
  # would undo its own config migrations.
  keepassxcSettings = (pkgs.formats.ini { }).generate "keepassxc-settings.ini" {
    Browser.Enabled = config.pass.keepassxc.browser.enable; # keepassxc-browser (programs/firefox)
    GUI = {
      ApplicationTheme = "classic";
      TrayIconAppearance = "monochrome-light";
    };
  };
in
{
  imports = [
    {
      options.pass.keepassxc.browser.enable =
        lib.mkEnableOption "KeePassXC browser integration";
    }
  ];

  home.packages = with pkgs; [
    pass
    gpg-tui
    keepassxc
    pinentry-all
    kdePackages.kleopatra
    (pkgs.symlinkJoin {
      name = "pinentry-rofi-wrapped";
      buildInputs = [ pkgs.makeWrapper ];
      paths = [ pkgs.pinentry-rofi ];
      postBuild = ''
        wrapProgram $out/bin/pinentry-rofi \
          --add-flags "-- -theme ${config.xdg.configHome}/rofi/Pinentry.rasi"
      '';
    })
  ];

  programs.which-key = {
    entries = [
      {
        key = "k";
        desc = "KeePass";
        cmd = "gtk-launch org.keepassxc.KeePassXC";
      }
    ];
  };

  # https://wiki.archlinux.org/title/XDG_Base_Directory
  home.sessionVariables = {
    PASSWORD_STORE_DIR = "${config.xdg.dataHome}/pass";
    GNUPGHOME = "${config.xdg.dataHome}/gnupg";
  };
  home.activation.keepassxcConfig =
    inputs.home-manager.lib.hm.dag.entryAfter [ "writeBoundary" ]
      ''
        run mkdir -p "${config.xdg.configHome}/keepassxc"
        run ${lib.getExe pkgs.crudini} --ini-options=nospace --merge "${config.xdg.configHome}/keepassxc/keepassxc.ini" < ${keepassxcSettings}
      '';

  # Ensure directory exists with secure permissions
  systemd.user.tmpfiles.rules = [
    "d ${config.xdg.dataHome}/pass 0700 - - -"
    "d ${config.xdg.dataHome}/gnupg 0700 - - -"
  ];

  # Override gpg-agent systemd user unit to pass GNUPGHOME
  systemd.user.services."gpg-agent" = {
    Unit = {
      Description = "GnuPG cryptographic agent and passphrase cache";
      Documentation = [ "man:gpg-agent(1)" ];
      Requires = "gpg-agent.socket";
    };
    Service = {
      Environment = "GNUPGHOME=${config.xdg.dataHome}/gnupg";
      ExecReload = "/usr/bin/gpgconf --reload gpg-agent";
      ExecStart = "/usr/bin/gpg-agent --supervised";
      Restart = "on-abort";
    };
  };
}
