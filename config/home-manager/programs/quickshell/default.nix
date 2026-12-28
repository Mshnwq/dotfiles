# programs/quickshell/default.nix
#
# Quickshell widgets. So far one: Omarchy's Radio Atlas (globe internet radio), run
# unmodified from its tack pin; Commons/ and Ui/ stand in for what omarchy-shell gives it.
# Colours come from pywal's colors.json. Waybar: custom/radio. Keys: SUPER+ALT+r.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  plugin = (import ../../.tack { }).radio-atlas;
  quickshell = config.lib.nixGL.wrap pkgs.quickshell;

  shell = pkgs.runCommandLocal "quickshell-radio-atlas" { } ''
    mkdir -p $out/plugins/radioatlas
    cp -r ${./shell.qml} $out/shell.qml
    cp -r ${./Commons} $out/Commons
    cp -r ${./Ui} $out/Ui
    cp -r ${plugin}/. $out/plugins/radioatlas/
  '';

  radio-atlas = pkgs.writeShellApplication {
    name = "radio-atlas";
    # Appended to by the caller's PATH for hyprctl and python3. The helpers call
    # /usr/bin/python3 (dbus, gi) and /usr/bin/ip from the host.
    runtimeInputs = [
      quickshell
      pkgs.bubblewrap
      pkgs.coreutils
      pkgs.curl
      pkgs.jq
      pkgs.mpv
      pkgs.socat
      pkgs.util-linux
      pkgs.wl-clipboard
    ];
    text = ''
      player=${shell}/plugins/radioatlas/radio-player
      status="''${XDG_RUNTIME_DIR}/omarchy-radio-atlas/status.json"

      call() { qs ipc -c radio-atlas call radio "$1"; }

      case "''${1:-toggle}" in
        toggle | random)
          action="''${1:-toggle}"
          call "$action" 2>/dev/null && exit
          qs -c radio-atlas -n -d
          for _ in $(seq 50); do
            sleep 0.1
            call "$action" 2>/dev/null && exit
          done
          echo "radio-atlas: the shell did not start; see: qs log -c radio-atlas" >&2
          exit 1
          ;;
        stop-resume)
          if jq -e '.running and (.stopped | not)' "$status" >/dev/null 2>&1; then
            "$player" stop
          elif jq -e '.stopped' "$status" >/dev/null 2>&1; then
            "$player" toggle
          else
            "$player" resume
          fi >/dev/null
          ;;
        volume-up | volume-down) "$player" "$1" >/dev/null ;;
        waybar)
          jq -c '
            (.running and (.stopped | not) and (.paused | not)) as $playing
            | {
                text: "\uf0ac",
                class: (if $playing then "playing" else "idle" end),
                tooltip: ((if $playing then "Playing: \(.title) · \(.volume)%"
                  elif .running then "Radio paused or stopped"
                  else "Radio Atlas" end) | @html)
              }' "$status" 2>/dev/null \
            || printf '{"text":"\uf0ac","class":"idle","tooltip":"Radio Atlas"}\n'
          ;;
        *)
          echo "usage: radio-atlas [toggle|random|stop-resume|volume-up|volume-down|waybar]" >&2
          exit 2
          ;;
      esac
    '';
  };
in
{
  # quickshell for `qs log -c radio-atlas`, and for the bar (config/quickshell/bar,
  # stowed; started by local/bin/executer/waybar.sh --start)
  home.packages = [
    quickshell
    radio-atlas
  ];
  xdg.configFile."quickshell/radio-atlas".source = shell;

  programs.which-key.entries = [
    {
      key = "R";
      desc = "Radio";
      cmd = "${lib.getExe radio-atlas} toggle";
    }
  ];
}
