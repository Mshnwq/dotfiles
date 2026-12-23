# programs/hypr/plugins.nix
# Hyprland plugins, switched with hypr.plugins.<name>.enable (user.nix). default.nix declares
# the options and links each enabled plugin to ~/.config/hypr/plugins/<name>.so.
# config/hypr/configs/*.lua loads it from there (hl.plugin.load) and must cope with the file
# being absent, as input.lua does for swipe-live.
#
# A plugin only loads into the exact Hyprland it was built against, so build it from
# inputs.hyprland and list it in pkgs/packages.nix (CI-built). See .claude/HYPR.md.
{ pkgs }:
{
  # Live, wrapping 3-finger workspace swipe. Disabled: Hyprland's built-in swipe.
  swipe-live = {
    file = "${pkgs.hypr-swipe-live}/lib/swipe-live.so";
    defaultEnable = false;
    description = "3-finger workspace swipe with a live preview that wraps around";
  };
}
