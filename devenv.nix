# devenv.nix
# Repo dev shell. `devenv shell` installs these git hooks (prek) into .git/hooks:
#   zwc                  keep config/zsh/**/*.zsh committed with its compiled .zwc
#   actionlint, yamlfmt  GitHub Actions workflows
#   deadnix              unused Nix bindings and arguments
# Run them by hand with `prek run` (staged files) or `prek run -a`.
# It also gives Neovim completion and go-to-definition for config/home-manager (nixd).
# And it gives Claude Code the MCP servers `nixos` (packages, NixOS and home-manager options)
# and `devenv` (devenv options and packages).
# core.hooksPath must stay unset: devenv installs into `git rev-parse --git-path hooks`.
{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:
let
  # Keep single blank lines between sections; yamlfmt's default deletes them.
  yamlfmtConf = pkgs.writeText "yamlfmt.yaml" ''
    formatter:
      type: basic
      retain_line_breaks_single: true
  '';

  # Reads the staged diff itself instead of taking file names from prek, so a deleted
  # .zsh also drops its .zwc. `zsh` and `git` come from PATH on purpose: a .zwc only
  # loads in the zsh version that compiled it, so it must be the login shell's zsh.
  zwcHook = pkgs.writeShellApplication {
    name = "zwc-hook";
    text = ''
      cd "$(git rev-parse --show-toplevel)"
      while IFS= read -r -d "" f; do
        if ! git cat-file -e ":$f" 2>/dev/null; then # deleted
          git rm -q -f --ignore-unmatch -- "$f.zwc"
          continue
        fi
        if ! git diff --quiet --no-ext-diff -- "$f"; then
          echo "zwc: $f has unstaged changes, stage or stash them first" >&2
          exit 1
        fi
        rm -f -- "$f.zwc"
        zsh -fc 'zcompile -R -- "$1.zwc" "$1"' _ "$f" || {
          echo "zwc: $f does not compile" >&2
          exit 1
        }
        git add -- "$f.zwc"
      done < <(git diff --cached --name-only -z --no-renames -- ':(glob)config/zsh/**/*.zsh')
    '';
  };
  # Neovim + nixd for config/home-manager: `nvim` in this shell is the usual one plus the
  # setup below. After adding or renaming an option: `:lsp restart nixd`.

  # The home-manager config for nixd: its `options` and `pkgs`, read from the working tree,
  # so go-to-definition opens the real files, with the inputs of the on-disk flake.lock.
  hmOptions = pkgs.writeText "hm-options.nix" ''
    { dir }:
    let
      lockOnly = builtins.path {
        path = /. + dir;
        name = "hm-flake-inputs";
        filter = p: _: builtins.elem (baseNameOf p) [ "flake.nix" "flake.lock" ];
      };
      inputs = (builtins.getFlake "path:''${builtins.unsafeDiscardStringContext lockOnly}").inputs;
      hm = inputs.home-manager;
      # home-manager's own entry point forces config.assertions; options don't need them
      rawEval =
        { pkgs, modules, lib ? pkgs.lib, extraSpecialArgs ? { }, ... }:
        let elib = import "''${hm}/modules/lib/stdlib-extended.nix" lib;
        in (elib.evalModules {
          modules = modules ++ import "''${hm}/modules/modules.nix" { inherit pkgs; lib = elib; check = false; minimal = false; };
          class = "homeManager";
          specialArgs = { modulesPath = "''${hm}/modules"; } // extraSpecialArgs;
        }) // { inherit pkgs; };
      self = { inherit inputs; outPath = dir; } // (import (/. + dir + "/flake.nix")).outputs (inputs // {
        inherit self;
        home-manager = hm // { lib = hm.lib // { homeManagerConfiguration = rawEval; }; };
      });
    in
    self.homeConfigurations.mshnwq
  '';

  # nixd, with two additions for user.nix: see shadow and module_file.
  nixdLua = pkgs.writeText "nixd.lua" ''
    -- realpath: /home is a symlink to /var/home, and stow links the directory into ~/.config
    local function real(path)
      return vim.uv.fs_realpath(path) or path
    end
    local dir = real("${config.devenv.root}/config/home-manager")
    local user_nix = dir .. "/user.nix"
    local hm = ('(import ${hmOptions} { dir = "%s"; })'):format(dir)

    local function in_hm(buf)
      return vim.startswith(real(vim.api.nvim_buf_get_name(buf)), dir .. "/")
    end

    -- `(tmux {` … `})` -> `{tmux={` … `};}`: same columns, but nixd then sees the option
    -- path tmux.*. Relies on nixfmt's layout: opener and closer on their own lines, same indent.
    -- The half-typed name on the cursor line gets a value, or it would swallow the next binding.
    local function shadow(lines, cur)
      local out, open = {}, nil
      for i, l in ipairs(lines) do
        local nxt = vim.trim(lines[i + 1] or "")
        if open and i == cur and l:match("^%s*[%a_][%w_.-]*$") and (nxt:match("^[%w_.-]+ =") or nxt:match("^[}#]")) then
          l = l .. " = null;"
        end
        local indent, name = l:match("^(%s*)%(([%w_-]+) {$")
        if name and not open then
          open, l = indent, indent .. "{" .. name .. "={"
        elseif open and l == open .. "})" then
          open, l = nil, l:sub(1, -2) .. ";}"
        end
        out[i] = l
      end
      return table.concat(out, "\n") .. "\n"
    end

    -- Module name in `with programs; [ … ]` -> where programs/ defines it (lib/import-dir.nix).
    local function module_file(params)
      local buf = vim.uri_to_bufnr(params.textDocument.uri)
      local line = vim.api.nvim_buf_get_lines(buf, params.position.line, params.position.line + 1, false)[1] or ""
      local name = line:match("^%s*%(?([%a][%w_.-]*)%s*{?$")
      local s, e = line:find(name or "\0", 1, true)
      if not s or params.position.character < s - 1 or params.position.character >= e then
        return
      end
      local parts = vim.split(name, ".", { plain = true })
      local function loc(file, lnum)
        local p = { line = lnum or 0, character = 0 }
        return { uri = vim.uri_from_fname(file), range = { start = p, ["end"] = p } }
      end
      local base = dir .. "/programs/" .. table.concat(parts, "/")
      for _, f in ipairs({ base .. ".nix", base .. "/default.nix" }) do
        if vim.uv.fs_stat(f) then
          return loc(f)
        end
      end
      -- an attribute of programs/default.nix, or of programs/<first part>.nix
      local file = #parts > 1 and (dir .. "/programs/" .. parts[1] .. ".nix") or (dir .. "/programs/default.nix")
      if vim.uv.fs_stat(file) then
        local n = 0
        for l in io.lines(file) do
          if l:match("^%s%s?" .. vim.pesc(parts[#parts]) .. " =") then
            return loc(file, n)
          end
          n = n + 1
        end
      end
    end

    local function start(dispatchers, config)
      local rpc = vim.lsp.rpc.start({
        "systemd-run", "--user", "--scope", "-q", "-p", "MemoryMax=2G", "-p", "MemorySwapMax=0", "nixd",
      }, dispatchers, { cwd = config and config.root_dir, env = { NIXPKGS_ALLOW_UNFREE = "1", ENABLE_SOPS = "true" } })
      local request, notify = rpc.request, rpc.notify
      local function is_user(p)
        return p and p.textDocument and real(vim.uri_to_fname(p.textDocument.uri)) == user_nix
      end
      local local_id = 0
      rpc.request = function(method, params, cb, on_reply)
        if method == "textDocument/definition" and is_user(params) then
          local found = module_file(params)
          if found then
            local_id = local_id - 1 -- negative: never clashes with nixd's own ids
            local id = local_id
            vim.schedule(function()
              if on_reply then
                on_reply(id)
              end
              cb(nil, found, id)
            end)
            return true, id
          end
        end
        return request(method, params, cb, on_reply)
      end
      rpc.notify = function(method, params)
        if is_user(params) and (method == "textDocument/didOpen" or method == "textDocument/didChange") then
          params = vim.deepcopy(params)
          local buf = vim.uri_to_bufnr(params.textDocument.uri)
          local cur = buf == vim.api.nvim_get_current_buf() and vim.api.nvim_win_get_cursor(0)[1] or nil
          local text = shadow(vim.api.nvim_buf_get_lines(buf, 0, -1, false), cur)
          if method == "textDocument/didOpen" then
            params.textDocument.text = text
          else
            params.contentChanges = { { text = text } }
          end
        end
        return notify(method, params)
      end
      return rpc
    end

    vim.lsp.config("nixd", {
      cmd = start,
      filetypes = { "nix" },
      root_dir = function(buf, on_dir)
        if in_hm(buf) then
          on_dir(dir)
        end
      end,
      settings = { nixd = { nixpkgs = { expr = hm .. ".pkgs" }, options = { ["home-manager"] = { expr = hm .. ".options" } } } },
    })
    vim.lsp.enable("nixd")

    -- nil keeps diagnostics; nixd answers the rest, or every `gd` would list two results
    vim.api.nvim_create_autocmd("LspAttach", {
      callback = function(ev)
        local c = vim.lsp.get_client_by_id(ev.data.client_id)
        if c and c.name == "nil_ls" and in_hm(ev.buf) then
          c.server_capabilities.definitionProvider = nil
          c.server_capabilities.completionProvider = nil
          c.server_capabilities.hoverProvider = nil
        end
      end,
    })
  '';

  # Runs the first `nvim` on PATH that is not this script.
  nvimHm = pkgs.writeShellScriptBin "nvim" ''
    self=$(realpath "$0")
    while IFS= read -r real; do
      [ "$(realpath "$real")" = "$self" ] || break
      real=
    done < <(type -aP nvim)
    [ -n "$real" ] || { echo "nvim: no other nvim on PATH" >&2; exit 127; }
    exec "$real" --cmd "luafile ${nixdLua}" "$@"
  '';
in
{
  packages = [
    nvimHm
    pkgs.tack
  ];

  cachix.pull = [ "mshnwq" ]; # the tools from devenv-init, built by its CI

  # Writes .mcp.json and .claude/settings.json (read-only links, both ignored by git);
  # your own settings go in .claude/settings.local.json. No tokens here.
  claude.code = {
    enable = true;
    mcpServers.nixos = {
      type = "stdio";
      command =
        lib.getExe
          inputs.devenv-init.packages.${pkgs.stdenv.hostPlatform.system}.dev-mcp-nixos;
      # args = [ "--idle" "5m" "--memory" "500M" ];
    };
    # devenv options and packages; hosted by devenv, because the local `devenv mcp` takes 3 GB
    mcpServers.devenv = {
      type = "http";
      url = "https://mcp.devenv.sh";
    };
    # devenv's default: `prek run` after every edit of Claude's. Hooks run at commit only.
    hooks.git-hooks-run.enable = lib.mkForce false;
  };

  git-hooks.hooks = {
    zwc = {
      enable = true;
      name = "zsh .zwc";
      entry = lib.getExe zwcHook;
      pass_filenames = false;
      always_run = true;
      stages = [ "pre-commit" ];
    };
    # YAML GitHub can't parse (a run with no jobs and no log), bad expressions, and
    # shellcheck findings in `run:` scripts.
    actionlint.enable = true;
    # Reports only. Pattern names (`{ pkgs, ... }:`) are left alone: a module only
    # receives the arguments it names, so the root flake.nix needs "unused" ones.
    deadnix = {
      enable = true;
      settings.noLambdaPatternNames = true;
      excludes = [ "\\.tack/default\\.nix$" ]; # generated by tack
    };
    yamlfmt = {
      enable = true;
      files = "^\\.github/.*\\.ya?ml$";
      settings = {
        configPath = "${yamlfmtConf}";
        lint-only = false;
      };
    };
  };

  # devenv runs this (`prek run -a`) before enterTest, which `devenv shell` also reaches:
  # it would format files and stage .zwc on every shell entry. Hooks run at commit only.
  tasks."devenv:git-hooks:run".before = lib.mkForce [ ];
}
