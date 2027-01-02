# programs/obsidian/default.nix
{
  lib,
  pkgs,
  config,
  inputs,
  ...
}:
let
  # Python for jupymd: its tooling (jupytext, jupyter_client) and the kernel
  # (ipykernel) share one env, with jlib installed as top-level modules so
  # notes keep doing `from track_time import ...`. Edits to ./jlib need a switch.
  python = pkgs.python3;
  jlib = python.pkgs.toPythonModule (
    pkgs.runCommand "jlib" { } ''
      site=$out/${python.sitePackages}
      mkdir -p $site
      cp ${./jlib}/*.py $site/
    ''
  );
  jupyterEnv = python.buildEnv.override {
    extraLibs = with python.pkgs; [
      jupytext
      jupyter-client
      ipykernel
      matplotlib
      jlib
    ];
    # ipykernel's kernel.json says argv[0] = "python". jupyter_client swaps
    # that for its own interpreter at launch, but jupymd's status bar runs it
    # from PATH and shows the system Python's version. Make it absolute.
    postBuild = ''
      for d in share share/jupyter share/jupyter/kernels share/jupyter/kernels/python3; do
        if [ -L "$out/$d" ]; then
          t=$(readlink -f "$out/$d"); rm "$out/$d"; mkdir "$out/$d"; ln -s "$t"/* "$out/$d"/
        fi
      done
      spec=$out/share/jupyter/kernels/python3/kernel.json
      src=$(readlink -f "$spec"); rm "$spec"
      ${python.interpreter} -c 'import json,sys; s=json.load(open(sys.argv[1])); s["argv"][0]=sys.argv[2]; json.dump(s,open(sys.argv[3],"w"),indent=1)' \
        "$src" "$out/bin/python3" "$spec"
    '';
  };
  # Electron gives a window per-pixel alpha only when it is created
  # transparent, which Obsidian never does on Linux; it also repaints the
  # window with the theme's opaque background at startup. Patch both, so the
  # transparent-editor snippet decides what shows the desktop. The names are
  # minified: on an Obsidian bump --replace-fail breaks the build, not the look.
  # So the version is pinned apart from nixpkgs: `tack update obsidian`, then
  # update the names here.
  obsidian-lock = (lib.importJSON ../../.tack/pins.lock.json).obsidian;
  obsidian = pkgs.obsidian.overrideAttrs (old: {
    inherit (obsidian-lock) version;
    src = pkgs.fetchurl { inherit (obsidian-lock) url sha256; };
    preInstall = (old.preInstall or "") + ''
      asar extract resources/obsidian.asar obsidian-src
      substituteInPlace obsidian-src/main.js \
        --replace-fail 'minHeight:150,backgroundColor:k||"#00000000",' \
                       'minHeight:150,transparent:!0,backgroundColor:"#00000000",' \
        --replace-fail 'y.setBackgroundColor(/^#[0-9a-f]{6}$/i.test(Ge)?Ge:"#00000000")' \
                       'y.setBackgroundColor("#00000000")'
      asar pack obsidian-src resources/obsidian.asar
    '';
  });
  plugins = pkgs.callPackage ./plugins.nix {
    inherit pkgs config;
    jupyterPython = lib.getExe' jupyterEnv "python3";
  };
  # Loaded after the layout is ready when obsidian.lazyLoad.enable is set, in
  # this order: the indexing ones (tasks, dataView, omnisearch) go late, or they
  # slow down the rest. Plugins not listed here still load at startup.
  lazyPlugins = with plugins; [
    shikiHighlighter
    jsEngine
    metaBind
    jupymd
    lovelyBases
    tasknotes
    templater
    advancedUri
    nodeFactor
    tasks
    dataView
    omnisearch
    git
  ];
  # Deferred plugins stay installed but leave community-plugins.json; the
  # lazy-loader plugin enables them instead.
  deferPlugins =
    enabled:
    let
      isLazy = plugin: builtins.elem plugin lazyPlugins;
      deferred = builtins.filter (plugin: builtins.elem plugin enabled) lazyPlugins;
    in
    map (
      plugin: plugin // lib.optionalAttrs (isLazy plugin) { enable = false; }
    ) enabled
    ++ [ (plugins.lazyLoader deferred) ];
  obsidian-dir = "Documents/Obsidian";
  inbox-dir = "0_Inbox";
  daily-dir = "1_Notes/Daily";
  templates-dir = "_templates";
  vaults = {
    Home = {
      enable = true;
      target = "${obsidian-dir}/Home";
    };
    Dummy = {
      enable = true;
      target = "${obsidian-dir}/Dummy";
    };
  };
  vaultDirs = map (v: builtins.baseNameOf v.target) (builtins.attrValues vaults);
in
# user.nix passes the obsidian.* options: (obsidian { nvim.enable = true; })
settings: {
  options.obsidian.syncthing.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };
  options.obsidian.nvim.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };
  options.obsidian.which-key.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };
  options.obsidian.wal.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Re-theme Obsidian per wal run (wal.targets.obsidian, modules/wal.nix).";
  };
  options.obsidian.lazyLoad.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = "Load the slower community plugins after the window is usable (./lazy-loader).";
  };

  config = lib.mkMerge [
    { obsidian = settings; }
    {
      # ensure it matches in notebookNavigator.settings
      sops.secrets.notebook-navigator = {
        mode = "0400";
        path = "${config.xdg.configHome}/obsidian-notebook-navigator.json";
      };

      # https://home-manager.dev/manual/unstable/options.xhtml#opt-programs.obsidian
      programs.obsidian = {
        enable = true;
        package = obsidian;
        vaults = vaults;
        # global settings
        defaultSettings = {
          communityPlugins =
            (if config.obsidian.lazyLoad.enable then deferPlugins else lib.id)
              (
                with plugins;
                [
                  editorTransparency
                  collapsibleCodeBlocks
                  frontmatterViewmode
                  notebookNavigator
                  shikiHighlighter
                  styleSettings
                  metadataHider
                  lovelyBases
                  advancedUri
                  # excalidraw
                  omnisearch
                  nodeFactor
                  tasknotes
                  templater
                  metaBind
                  jsEngine
                  dataView
                  # liveSync
                  jupymd
                  tasks
                  git
                ]
                ++ lib.optional config.obsidian.nvim.enable nvimSync
              );
          hotkeys = import ./hotkeys.nix { };
          cssSnippets = import ./snippets.nix { inherit pkgs; };
          appearance = {
            "cssTheme" = "pywal-theme"; # no need theme = {} with my init script
            "showRibbon" = false;
            # "showViewHeader" = false; # First figure out how to access the options list
          };
          app = {
            "alwaysUpdateLinks" = true;
            "attachmentFolderPath" = "_attachments";
            "defaultViewMode" = "preview";
            "newFileFolderPath" = inbox-dir;
            "newFileLocation" = "folder";
            "openBehavior" = "";
            "propertiesInDocument" = "visible";
            "promptDelete" = false;
            "showInlineTitle" = false;
            "spellcheck" = false;
            "trashOption" = "local";
            "vimMode" = false;
            "userIgnoreFilters" = [
              "_templates/"
            ];
          };
          corePlugins = [
            # "audio-recorder"
            {
              name = "backlink";
              settings = {
                "backlinkInDocument" = false;
              };
            }
            "bases"
            # "bookmarks"
            "canvas"
            "command-palette"
            {
              name = "daily-notes";
              settings = {
                "folder" = daily-dir;
                "format" = "YYYY-MM-DD-ddd";
                "template" = "${templates-dir}/daily";
              };
            }
            "editor-status"
            # "file-explorer" # use notebookNavigator
            "file-recovery"
            # "footnotes"
            # "global-search" # use omnisearch
            "graph"
            # "markdown-importer"
            # "note-composer"
            "outgoing-link"
            "outline"
            # "page-preview"
            # "properties"
            # "publish"
            # "random-note"
            # "slash-command"
            # "slides"
            # "switcher" # use notebookNavigator/omnisearch
            # "sync"
            # "tag-pane" # use notebookNavigator
            {
              name = "templates";
              settings = {
                "folder" = templates-dir;
                "dateFormat" = "YYYY-MM-DD";
                "timeFormat" = "HH:mm A";
              };
            }
            # "webviewer"
            "word-count"
            # "workspaces"
            # "zk-prefixer"
          ];
        };
      };

      # Declarative version, commented out until reviewed (replaces obsidianInit below):
      # # force: the wal hook re-creates theme.css at runtime (and Style Settings may
      # # rewrite its data.json), which replaces home-manager's link.
      # home.file = lib.mkMerge (
      #   map (
      #     vault:
      #     let
      #       dir = "${vault.target}/.obsidian";
      #       link = config.lib.file.mkOutOfStoreSymlink;
      #     in
      #     lib.mkIf vault.enable {
      #       "${dir}/themes/pywal-theme/theme.css" = {
      #         force = true;
      #         source = link "${config.xdg.configHome}/obsidian/pywal-theme.css";
      #       };
      #       # Obsidian (1.15+) ignores a theme whose manifest name differs from its folder name.
      #       "${dir}/themes/pywal-theme/manifest.json" = {
      #         force = true;
      #         text = builtins.toJSON {
      #           name = "pywal-theme";
      #           version = "1.0.0";
      #           author = "Mshnwq";
      #         };
      #       };
      #       "${dir}/plugins/obsidian-style-settings/data.json" = {
      #         force = true;
      #         source = link "${config.xdg.cacheHome}/wal/custom-obsidian-style-settings.json";
      #       };
      #     }
      #   ) (builtins.attrValues vaults)
      # );

      # # obsidian.json is written by Obsidian too, so this one key is merged in.
      # home.activation.obsidianFrame =
      #   inputs.home-manager.lib.hm.dag.entryAfter [ "obsidian" ]
      #     ''
      #       # https://github.com/nix-community/home-manager/blob/master/modules/programs/obsidian.nix#L581
      #       OBSIDIAN_CONFIG="${config.xdg.configHome}/obsidian/obsidian.json"
      #       if [ -f "$OBSIDIAN_CONFIG" ] && ! ${lib.getExe pkgs.jq} -e '.frame' "$OBSIDIAN_CONFIG" > /dev/null 2>&1; then
      #         tmp="$(mktemp)"
      #         run ${lib.getExe pkgs.jq} '. + {"frame": "native"}' "$OBSIDIAN_CONFIG" > "$tmp"
      #         run install -m644 "$tmp" "$OBSIDIAN_CONFIG"
      #         rm -f "$tmp"
      #       fi
      #     '';

      home.activation.obsidianInit =
        inputs.home-manager.lib.hm.dag.entryAfter [ "obsidian" ]
          ''
            for vault in ${lib.concatStringsSep " " vaultDirs}; do
              theme_dir="${obsidian-dir}/$vault/.obsidian/themes/pywal-theme"
              # Obsidian (1.15+) ignores a theme whose manifest name differs from
              # its folder name, so always rewrite it to match.
              mkdir -p "$theme_dir"
              ln -sfn \
                "${config.xdg.configHome}/obsidian/pywal-theme.css" \
                "$theme_dir/theme.css"
              ${lib.getExe pkgs.jq} -n \
                '{ name: "pywal-theme", version: "1.0.0", author: "Mshnwq" }' \
                > "$theme_dir/manifest.json"
              style_dir="${obsidian-dir}/$vault/.obsidian/plugins/obsidian-style-settings"
              if [ -d "$style_dir" ]; then
                ln -sf \
                  "${config.xdg.cacheHome}/wal/custom-obsidian-style-settings.json" \
                  "$style_dir/data.json"
              fi
            done
            # https://github.com/nix-community/home-manager/blob/master/modules/programs/obsidian.nix#L581
            OBSIDIAN_CONFIG="${config.xdg.configHome}/obsidian/obsidian.json"
            if [ -f "$OBSIDIAN_CONFIG" ] && ! ${lib.getExe pkgs.jq} -e '.frame' "$OBSIDIAN_CONFIG" > /dev/null 2>&1; then
              tmp="$(mktemp)"
              run ${lib.getExe pkgs.jq} '. + {"frame": "native"}' "$OBSIDIAN_CONFIG" > "$tmp"
              run install -m644 "$tmp" "$OBSIDIAN_CONFIG"
              rm -f "$tmp"
            fi
          '';
    }

    # Each vault's pywal-theme/theme.css links (obsidianInit above) to this target's
    # copy. Obsidian doesn't notice a file changing behind a symlink, but re-themes
    # at once when the symlink itself is replaced, so the hook re-creates it. The
    # hook also sets the tasknotes "normal" priority colour (color9), which lives in
    # the plugin's own data.json.
    {
      wal.targets.obsidian = {
        mode = lib.mkDefault (if config.obsidian.wal.enable then "auto" else "off");
        files."obsidian/pywal-theme.css" = "custom-obsidian.css";
        hook = lib.mkDefault ''
          local vault theme
          for vault in ${lib.concatStringsSep " " vaultDirs}; do
            theme="$HOME/${obsidian-dir}/$vault/.obsidian/themes/pywal-theme/theme.css"
            [[ -d ''${theme%/*} ]] || continue
            ln -sfn "$CFG_HOME/obsidian/pywal-theme.css" "$theme.new" &&
              mv -fT "$theme.new" "$theme"
          done

          local tasknotes="$HOME/${obsidian-dir}/Home/.obsidian/plugins/tasknotes/data.json" tmp
          [[ -f $tasknotes ]] || return 0
          # Colour the "normal" priority by id. jq writes 2-space JSON like Obsidian does, and the
          # file is replaced only when the colour changed, so Syncthing sees no churn.
          tmp=$(mktemp "$tasknotes.XXXXXX") || return 1
          if ${lib.getExe pkgs.jq} --arg c "$color9" \
            'if .customPriorities then .customPriorities |= map(if .id == "normal" then .color = $c else . end) else . end' \
            "$tasknotes" >"$tmp" && ! cmp -s "$tmp" "$tasknotes"; then
            chmod --reference="$tasknotes" "$tmp" && mv "$tmp" "$tasknotes"
          fi
          rm -f "$tmp"
        '';
      };
    }

    (lib.mkIf config.obsidian.syncthing.enable {
      # Lifecycle: socket triggers → proxy starts → container starts → idle timeout → all stop
      systemd.user.sockets.syncthing-proxy = {
        Unit = {
          Description = "Syncthing Proxy Socket";
        };
        Socket = {
          ListenStream = "127.0.0.1:8384";
          KeepAlive = true;
          KeepAliveTimeSec = 15;
          KeepAliveIntervalSec = 5;
          KeepAliveProbes = 3;
        };
        Install = {
          WantedBy = [ "sockets.target" ];
        };
      };

      systemd.user.services.syncthing-proxy = {
        Unit = {
          Description = "Syncthing Proxy Service";
          Requires = [ "syncthing.service" ];
          After = [ "syncthing.service" ];
          StopWhenUnneeded = true;
        };
        Service = {
          Type = "notify";
          ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd --exit-idle-time=15 127.0.0.1:8383";
          Restart = "no";
        };
      };

      # https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html
      home.file.".config/containers/systemd/syncthing.container".text = ''
        [Unit]
        Description=Syncthing
        BindsTo=syncthing-proxy.service

        [Container]
        Image=docker.io/syncthing/syncthing:latest
        AutoUpdate=registry
        PublishPort=127.0.0.1:8383:8384
        PublishPort=22000:22000/tcp
        PublishPort=22000:22000/udp
        PublishPort=21027:21027/udp
        UserNS=keep-id:uid=1000,gid=1000
        Volume=%h/.config/syncthing:/var/syncthing/config:Z
        Volume=%h/Documents/Syncthing/share1:/var/syncthing/share1:Z
        Volume=%h/Documents/Syncthing/share2:/var/syncthing/share2:Z

        [Service]
        Restart=on-failure
        TimeoutStopSec=5
        TimeoutStartSec=900

        [Install]
        WantedBy=
      '';
    })

    (lib.mkIf config.obsidian.nvim.enable {
      xdg.mimeApps = {
        # for advanced uri to work
        defaultApplications = {
          "x-scheme-handler/obsidian" = "md.obsidian.Obsidian.desktop"; # renamed upstream in 1.15
        };
      };
      # BUG: Does not work on empty .md file
      # because its an Mimetype: inode/empty
      xdg.desktopEntries.obsidian-nvim = {
        name = "Neovim Obsidian";
        icon = "nvim";
        terminal = false;
        exec = "nvim-open-obsidian %F";
        type = "Application";
        categories = [ "TextEditor" ];
        mimeType = [
          "text/x-script.python"
          "text/markdown"
          "text/plain"
        ];
      };
      home.packages = [
        (pkgs.writeShellScriptBin "nvim-open-obsidian" ''
          _send() { sleep 0.4 && nvim --server "$SOCKET" --remote-send "$1"; }
          SOCKET="/tmp/nvim-obsidian-server.sock"
          # /home links to /var/home: resolve both, or the vault is not recognised
          OBSIDIAN_DIR=$(realpath "$HOME/${obsidian-dir}")
          file=$(realpath -m -- "''${1:-.}")
          # tmux-continuum can bring back the Obsidian session after a reboot,
          # with no window on it: nvim is then running (or not) detached
          _shown() { ! tmux has-session -t Obsidian 2>/dev/null || [[ -n $(tmux list-clients -t Obsidian 2>/dev/null) ]]; }
          relative="''${file#$OBSIDIAN_DIR/}"
          vault_name="''${relative%%/*}"
          vault_dir="$OBSIDIAN_DIR/$vault_name"
          # For a file in a vault with no daily note yet today, create and open it
          _daily() {
            [[ $file == "$OBSIDIAN_DIR"/*/* ]] || return 0
            [[ -e "$vault_dir/${daily-dir}/$(LC_ALL=C date +%Y-%m-%d-%a).md" ]] ||
              _send '<C-\><C-n>:Obsidian today<CR>'
          }
          if [[ -S "$SOCKET" ]] && _shown; then
            nvim --server "$SOCKET" --remote "$file"
            _daily
          else
            if [[ -S "$SOCKET" ]]; then
              # restored session whose nvim is alive: show it, then open the file
              nvim --server "$SOCKET" --remote "$file"
              cmd=(tmux attach -t Obsidian)
            else
              # restored session whose nvim did not come back: start over
              tmux kill-session -t Obsidian 2>/dev/null
              cmd=(tmux new -s Obsidian nvim --listen "$SOCKET" "$file")
            fi
            kitty -c $HOME/.config/kitty/kitty-hide.conf -d "$vault_dir" \
              -o font_size=10 -e "''${cmd[@]}" &
            # sleep 1 || tmux rename-window nvim
            sleep 1
            hyprctl dispatch "hl.dsp.window.tag({ tag = \"+$vault_name\" })" 
            hyprctl dispatch 'hl.dsp.layout("swapwithmaster")'
            hyprctl dispatch 'hl.dsp.layout("mfact exact 0.5525")'
            sleep 0.8
            _send ':lua require("lazy").load({ plugins = "obsidian.nvim" })<CR>'
            sleep 0.8
            _send ':lua require("lazy").load({ plugins = "render-markdown.nvim" })<CR>'
            _send ':lua require("nvchad.utils").reload()<CR>'
            _send ':lua require("render-markdown").toggle()<CR>'
            _daily
          fi
        '')
      ];
    })

    (lib.mkIf config.obsidian.which-key.enable {
      programs.which-key = {
        entries = [
          {
            key = "o";
            desc = "Obsidian";
            cmd = "gtk-launch md.obsidian.Obsidian";
          }
        ];
      };
    })
  ];
}
