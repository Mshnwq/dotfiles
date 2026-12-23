# lib/nixgl-wrapper.nix
{ lib }:
{
  # Creates a nixGL wrapper script in ~/.local/bin
  mkNixGLWrapper =
    {
      name,
      command,
      envVars ? "",
      extraArgs ? "",
      nixGLVariant ? "nixGL",
      # Shell run before the exec (must not fail the launch: add `|| true`).
      preCommand ? "",
      # Unit properties (["MemoryMax=6G" ...]). When set, the program runs in its own
      # transient scope under app.slice instead of the caller's cgroup.
      scopeProperties ? [ ],
    }:
    let
      arg0 = builtins.baseNameOf command;
      launch = "${
        lib.optionalString (envVars != "") "env ${envVars} "
      }${nixGLVariant} ${command} ${extraArgs} \"$@\"";
      # Without a reachable user manager the program still starts, just unscoped.
      scoped = ''
        scope=()
        if [[ -S "''${XDG_RUNTIME_DIR:-}/systemd/private" ]]; then
          scope=(systemd-run --user --scope --quiet --collect --expand-environment=no
            --slice=app.slice ${lib.concatMapStringsSep " " (p: "-p ${lib.escapeShellArg p}") scopeProperties} --)
        fi
        exec "''${scope[@]}" ${launch}
      '';
    in
    {
      home.file.".local/bin/${name}" = {
        executable = true;
        text = ''
          #!/usr/bin/env bash
          ${lib.optionalString (preCommand != "") "${preCommand}\n"}${
            if scopeProperties == [ ] then "exec -a \"${arg0}\" ${launch}\n" else scoped
          }'';
      };
    };
}
