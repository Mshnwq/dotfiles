# programs/infra.nix
{
  inputs,
  config,
  pkgs,
  lib,
  ...
}:
let
  pkgs-stable = import inputs.nixpkgs-stable {
    inherit (pkgs.stdenv.hostPlatform) system;
  };
in
{
  home.packages =
    with pkgs;
    [
      podman-compose
      # lazydocker speaks the Docker API: point it at podman's user socket, and
      # start that socket on demand (it is installed by the image but not
      # enabled). Wrapped instead of a global DOCKER_HOST, which terraform and
      # teleport trip over (see the link under sessionVariables).
      (writeShellScriptBin "lazydocker" ''
        systemctl --user start podman.socket
        export DOCKER_HOST="unix://''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/podman/podman.sock"
        exec ${lazydocker}/bin/lazydocker "$@"
      '')
      # tailscale
      kubectx
      k9s
    ]
    # NOTE: kubectl must stay version-compatible with k3s on the servers, so it
    # tracks stable. Kubernetes supports kubectl one minor version either side of
    # the API server: @26.11 kubectl v1.37.2 vs k3s_1_37 is within that skew.
    ++ [ pkgs-stable.kubectl ];
  home.sessionVariables = {
    KUBECONFIG = "${config.xdg.configHome}/kube";
    KUBECACHEDIR = "${config.xdg.cacheHome}/kube";
    # tenv, Terraform and Terramate don't follow XDG by themselves (~/.tenv, ~/.terraform.d, ~/.terramate.d).
    # OpenTofu does, but only while ~/.terraform.d doesn't exist.
    TENV_ROOT = "${config.xdg.dataHome}/tenv";
    CHECKPOINT_DISABLE = "1"; # no update checks by Terraform and Terramate
    TM_CLI_CONFIG_FILE = "${config.xdg.configHome}/terramate/config.hcl";
    TUF_ROOT = "${config.xdg.dataHome}/sigstore/root";
    # https://github.com/hashicorp/terraform/issues/15389
    # https://github.com/gravitational/teleport/issues/7222
    # DOCKER_HOST = unix://$XDG_RUNTIME_DIR/podman/podman.sock;
    # https://github.com/sigstore/cosign/commit/32a2d62a9992b1b990f3747e0bbb1533529d7e14
  };
  xdg.configFile."terramate/config.hcl".text = ''
    user_terramate_dir = "${config.xdg.dataHome}/terramate"
  '';
  home.file."${config.xdg.configHome}/k9s/aliases.yaml" = {
    force = true;
    text = ''
      aliases:
        jo: jobs
        ro: roles
        dp: deployments
        sec: v1/secrets
        rb: rolebindings
        cr: clusterroles
        np: networkpolicies
        crb: clusterrolebindings
    '';
  };
  home.file."${config.xdg.configHome}/k9s/config.yaml" = {
    force = true;
    text = ''
      k9s:
        refreshRate: 2
        maxConnRetry: 5
        readOnly: false
        noExitOnCtrlC: false
        apiServerTimeout: 15s
        liveViewAutoRefresh: false
        portForwardAddress: localhost
        screenDumpDir: ${config.xdg.stateHome}/k9s/screen-dumps
        ui:
          skin: pywal
          noIcons: true
          headless: false
          logoless: false
          reactive: false
          crumbsless: true
          splashless: true
          enableMouse: true
          useFullGVRTitle: false
          defaultsToFullScreen: false
        skipLatestRevCheck: false
        disablePodCounting: false
        shellPod:
          image: busybox:1.35.0
          namespace: default
          limits:
            memory: 100Mi
            cpu: 100m
        imageScans:
          enable: false
          exclusions:
            labels: {}
            namespaces: []
        logger:
          tail: 100
          buffer: 5000
          showTime: false
          textWrap: false
          sinceSeconds: -1
          disableAutoscroll: false
        thresholds:
          cpu:
            critical: 90
            warn: 70
          memory:
            critical: 90
            warn: 70
        defaultView: ""
    '';
  };

  imports = [
    (
      { config, ... }:
      {
        options.k9s.wal.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Recolour the k9s skin per wal run (wal.targets.k9s, modules/wal.nix).";
        };
        # Files only: the app reads its theme when it starts. Disabled = "off": the
        # file links straight to the global ~/.cache/wal render.
        config.wal.targets.k9s = {
          mode = lib.mkDefault (if config.k9s.wal.enable then "auto" else "off");
          files."k9s/skins/pywal.yaml" = "custom-k9s.yaml";
        };
      }
    )
  ];
}
