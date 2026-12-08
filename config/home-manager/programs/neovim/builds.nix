{
  pkgs,
  lib,
  ...
}:
{
  dclint = pkgs.buildNpmPackage rec {
    pname = "dclint";
    version = "3.1.0";
    src = pkgs.fetchFromGitHub {
      owner = "zavoloklom";
      repo = "docker-compose-linter";
      rev = "v${version}";
      sha256 = "sha256-bHu6EtMeMFrhR0oZYGCG/fd26FGO1JlBMDU8kd2xio4=";
    };
    npmDepsHash = "sha256-N9UiemBlFz88EAdbTazz29YQQGxG3ZYX1tRxhQkEMsE=";
    npmDepsHook = ''
      export NPM_CONFIG_REGISTRY=https://registry.npmmirror.com
      export NPM_CONFIG_FETCH_TIMEOUT=1200000
      export NPM_CONFIG_FETCH_RETRIES=10
    '';
    npmBuildScript = "build";
    nativeBuildInputs = [
      pkgs.nodejs
      pkgs.typescript
    ];
    installPhase = ''
      runHook preInstall
      mkdir -p $out/lib/node_modules
      cp -r . $out/lib/node_modules/${pname}
      pushd $out/lib/node_modules/${pname}
        sed -i 's|"outDir": "./dist"|"outDir": "./lib"|' tsconfig.json
        echo "==> Building from vendored deps..."
      popd
      mkdir -p $out/bin
      makeWrapper ${pkgs.nodejs}/bin/node $out/bin/dclint \
        --add-flags "$out/lib/node_modules/${pname}/bin/dclint.cjs"
      runHook postInstall
    '';
    meta = with lib; {
      description = "Docker Compose Linter (DCLint) to analyze, validate, and fix Docker Compose files";
      license = licenses.mit;
      homepage = "https://github.com/zavoloklom/docker-compose-linter";
    };
  };
}
