# pkgs/caveman.nix
# caveman (github.com/JuliusBrussee/caveman): terse replies, in two forms.
# - the package itself: the whole Claude Code plugin (claude.plugins.caveman)
# - `.skill`: only skills/caveman (claude.skills.caveman)
#
# Changes to the plugin:
# - its hooks run a bundled node. Upstream takes `node` from PATH, and does
#   nothing, silently, when there is none.
# - it does not ask Claude to add its badge to settings.json as a status line.
# Only what Claude Code loads is copied, so the 32 MiB repo stays out of the
# closure.
#
# To update: bump rev and hash, and read the diff: the hooks run on every prompt.
{
  lib,
  stdenvNoCC,
  runCommandLocal,
  fetchFromGitHub,
  nodejs-slim,
}:
let
  node = lib.getExe nodejs-slim;
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "caveman";
  version = "5.1.0";

  src = fetchFromGitHub {
    owner = "JuliusBrussee";
    repo = "caveman";
    rev = "c5fea1e0b4f1a619f1c92f0ca5faa78d746bff97"; # 2026-12-08
    hash = "sha256-Hra/NLY0SHebQ/UtflCmbmQ2+jGlYnNFcRpi0lqNTpE=";
  };

  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;

  postPatch = ''
    substituteInPlace .claude-plugin/plugin.json \
      --replace-fail 'command -v node >/dev/null 2>&1 || exit 0; ' "" \
      --replace-fail '; node \"$HOOK_ROOT' '; ${node} \"$HOOK_ROOT'
    substituteInPlace commands/caveman-init.md \
      --replace-fail 'node "''${CLAUDE_PLUGIN_ROOT}' '${node} "''${CLAUDE_PLUGIN_ROOT}'
    substituteInPlace src/hooks/caveman-activate.js \
      --replace-fail 'if (!hasStatusline && (' 'if (false && ('
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 -t $out/.claude-plugin .claude-plugin/plugin.json
    install -Dm644 -t $out/agents agents/*.md
    install -Dm644 -t $out/commands commands/*.md
    mkdir -p $out/skills $out/src $out/installer
    for skill in skills/*/SKILL.md; do
      cp -r "$(dirname "$skill")" $out/skills/
    done
    cp -r src/hooks src/tools src/rules $out/src/
    cp -r installer/lib $out/installer/
    cp LICENSE* NOTICE $out/
    runHook postInstall
  '';

  passthru.skill = runCommandLocal "caveman-skill" { } ''
    cp -r ${finalAttrs.src}/skills/caveman $out
  '';

  meta = {
    description = "Terse replies for Claude Code, as a plugin or a single skill";
    homepage = "https://github.com/JuliusBrussee/caveman";
    platforms = lib.platforms.linux;
  };
})
