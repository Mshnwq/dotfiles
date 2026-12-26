# lib/switches.nix
# Switches read from the environment. flake.nix adds them to `inputs`, so every module sees
# inputs.useSops, inputs.hasNvidia and inputs.hmProfile. builtins.getEnv returns "" in pure
# evaluation, so they need --impure.
{
  # ENABLE_SOPS=true: the real secrets instead of the dummy ones.
  useSops = builtins.getEnv "ENABLE_SOPS" == "true";

  # Whether this machine has a working proprietary NVIDIA driver.
  #
  # This was detected by reading /etc/bazzite/image_name, which is wrong
  # twice over: it reads runtime state at evaluation time, and that file
  # is a LOCAL /etc file, so it survives a `bootc switch`. On a machine
  # rebased off Bazzite it still reads "bazzite-nvidia" while the driver
  # is gone -- nixGL then installs nvidiaPrime/nixGLNvidia wrappers that
  # cannot work, and the Hyprland session fails to start.
  #
  # Explicit opt-in instead, the same shape as ENABLE_SOPS. Default
  # false, because a machine without the driver is the safe assumption:
  # a missing wrapper is a much easier failure to read than a broken one.
  hasNvidia = builtins.getEnv "ENABLE_NVIDIA" == "true";

  # Which module set user.nix imports: "full" (default) or "minimal".
  # Set with HM_PROFILE=minimal.
  hmProfile =
    let
      raw = builtins.getEnv "HM_PROFILE";
      value = if raw == "" then "full" else raw;
    in
    if
      builtins.elem value [
        "minimal"
        "full"
      ]
    then
      value
    else
      throw "HM_PROFILE must be \"minimal\" or \"full\", got \"${value}\"";
}
