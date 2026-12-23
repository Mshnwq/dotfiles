# programs/default.nix
args@{
  self,
  lib,
  pkgs,
  config,
  inputs,
  ...
}:
(lib.mapAttrs (_: expr: if lib.isFunction expr then expr args else expr) (
  lib.importDir' ./. "default.nix"
))
// {
  default = {
    # pywal targets for btop, kitty, dunst, waybar, zathura, rofi and alacritty
    # (modules/wal.nix). When disabled, mode is "off": the theme file still links to
    # the global ~/.cache/wal render.
    imports = [
    (
      { config, ... }:
      {
        options.zathura.wal.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Recolour zathura per wal run; Ctrl+r toggles recolor (wal.targets.zathura, modules/wal.nix).";
        };
        # Files only: the app reads its theme when it starts. Disabled = "off": the
        # file links straight to the global ~/.cache/wal render.
        config.wal.targets.zathura = {
          mode = lib.mkDefault (if config.zathura.wal.enable then "auto" else "off");
          files."zathura/zathurarc" = "colors-zathura";
        };
      }
    )
    (
      { config, ... }:
      {
        options.rofi.wal.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Recolour rofi menus per wal run (wal.targets.rofi, modules/wal.nix).";
        };
        # Files only: the app reads its theme when it starts. Disabled = "off": the
        # file links straight to the global ~/.cache/wal render.
        config.wal.targets.rofi = {
          mode = lib.mkDefault (if config.rofi.wal.enable then "auto" else "off");
          files."rofi/shared.rasi" = "custom-rofi.rasi";
        };
      }
    )
    (
      { config, ... }:
      {
        options.alacritty.wal.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Recolour alacritty per wal run (wal.targets.alacritty, modules/wal.nix).";
        };
        # Files only: the app reads its theme when it starts. Disabled = "off": the
        # file links straight to the global ~/.cache/wal render.
        config.wal.targets.alacritty = {
          mode = lib.mkDefault (if config.alacritty.wal.enable then "auto" else "off");
          files."alacritty/colors-alacritty.toml" = "colors-alacritty.toml";
        };
      }
    )
      (
        { config, ... }:
        {
          options.btop.wal.enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Theme btop per wal run and restart TopTerm (wal.targets.btop).";
          };
          options.kitty.wal.enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Theme kitty per wal run and reload open windows (wal.targets.kitty).";
          };
          config.wal.targets.btop = {
            mode = lib.mkDefault (if config.btop.wal.enable then "auto" else "off");
            files."btop/themes/pywal.theme" = "custom-btop.theme";
            # btop reads its theme only at start.
            hook = lib.mkDefault ''
              _relaunch \
                --kind title \
                --kill-cmd "pkill btop" \
                --window-filter "TopTerm" \
                --launch-cmd "OpenApps --top"
            '';
          };
          options.dunst.wal.enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Recolour dunst and its volume/brightness icons per wal run (wal.targets.dunst).";
          };
          config.wal.targets.dunst = {
            mode = lib.mkDefault (if config.dunst.wal.enable then "auto" else "off");
            files."dunst/dunstrc" = "custom-dunstrc";
            # Icons go into the current rice's assets (read by the waybar volume and
            # brightness scripts); stow ignores them, so the repo is not touched.
            hook = lib.mkDefault ''
              local rice assets_dir svg
              [[ -n "$color4" ]] || return 1
              rice=$(<"$CFG_HOME/dots/.rice")
              assets_dir="$CFG_HOME/dots/rices/$rice/assets"

              # Generate notification icons with ImageMagick
              local -A icons=(
                ["brightness.png"]=""
                ["volume_high.png"]="󰕾"
                ["volume_medium.png"]="󰖀"
                ["volume_low.png"]="󰕿"
                ["volume_mute.png"]="󰝟"
              )

              local icon glyph
              for icon in "''${!icons[@]}"; do
                glyph=''${icons[$icon]}
                magick -pointsize 64 -size 64x64 xc:transparent \
                  -fill "''${color4}" -font 'JetBrainsMono-NF-ExtraBold' \
                  -draw "gravity center text 0 0 '$glyph'" "$assets_dir/$icon"
              done

              # Update lock icon colors
              for svg in locked.svg unlocked.svg; do
                [[ -f "$assets_dir/$svg" ]] &&
                  sed -i "s/color:#.*/color:$color4; }/" "$assets_dir/$svg"
              done

              # dunst 1.13 reloads its settings in place (dunstrc is the per-target copy);
              # start it instead when it is not running.
              dunstctl reload "$CFG_HOME/dunst/dunstrc" 2>/dev/null
            '';
          };
          options.waybar.wal.enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Recolour waybar per wal run (wal.targets.waybar).";
          };
          config.wal.targets.waybar = {
            mode = lib.mkDefault (if config.waybar.wal.enable then "auto" else "off");
            files = {
              "waybar/colors-waybar.css" = "colors-waybar.css"; # @import-ed by theme.css
              "waybar/clock-date.jsonc" = "custom-waybar-clock.jsonc"; # "include"-d by config.jsonc
            };
            # SIGUSR2: waybar reloads config, includes and style in place. Not started
            # when it isn't running (waybar.sh --kill stays killed). Matched by command
            # line: the Nix wrapper renames the process to .waybar-wrapped.
            hook = lib.mkDefault "pkill -USR2 -f '^waybar( |$)' || true";
          };
          config.wal.targets.kitty = {
            mode = lib.mkDefault (if config.kitty.wal.enable then "auto" else "off");
            # Included by config/kitty/theme.conf.
            files."kitty/custom-kitty.conf" = "custom-kitty.conf";
            # Reload every kitty over its remote-control socket. _kitten,
            # _kitty_sockets, $KITTY_CONF and $TMUX_SOCKET stay in wal.sh.
            hook = lib.mkDefault ''
              # shellcheck disable=SC2329
              _callback() { _kitten "$1" "$2"; }
              local cmd=("load-config" "$KITTY_CONF")
              _kitty_sockets _callback "''${cmd[@]}"
              [[ -S $TMUX_SOCKET ]] &&
                _kitten "$TMUX_SOCKET" "''${cmd[@]}"
            '';
          };
        }
      )
    ];

    home.packages = with pkgs; [
      age
      sops
      dialog
      zathura
      cmatrix
      alacritty
      nvtop # GPU monitor (all vendors)
      kitty
      dunst
      lm_sensors
      networkmanager_dmenu
      (pkgs.symlinkJoin {
        name = "less";
        buildInputs = [ pkgs.makeWrapper ];
        paths = [ pkgs.less ];
        postBuild = ''
          wrapProgram $out/bin/less --add-flags "--mouse"
        '';
      })
      (pkgs.symlinkJoin {
        name = "rofi-bluetooth-wrapped";
        buildInputs = [ pkgs.makeWrapper ];
        paths = [ pkgs.rofi-bluetooth ];
        postBuild = ''
          wrapProgram $out/bin/rofi-bluetooth \
            --add-flags "-- -theme ${config.xdg.configHome}/rofi/Bluetooth.rasi"
        '';
      })
      # https://www.youtube.com/watch?v=fjoGZ90bOzw
      # claude-code # I need cli ? XXX pipes to w3m, & ?? XXX to claude
      # use it with kitty image support
      (pkgs.symlinkJoin {
        name = "w3m";
        buildInputs = [ pkgs.makeWrapper ];
        paths = [ pkgs.w3m ];
        postBuild = ''
          wrapProgram $out/bin/w3m \
            --set W3M_DIR "${config.xdg.stateHome}/w3m" \
            --add-flags "-o display_image=1 -o inline_img_protocol=4"
        '';
      })
    ];

    # dunst is installed as a package below, but the package alone is not
    # enough: its D-Bus service file declares SystemdService=dunst.service,
    # so D-Bus refuses to activate it unless that unit exists. Without this,
    # notify-send and dunstify fail with
    #   GDBus.Error:org.freedesktop.DBus.Error.ServiceUnknown
    #
    # `settings` is deliberately left unset. The module only writes
    # ~/.config/dunst/dunstrc when settings != {}, so leaving it empty lets
    # the pywal-generated dunstrc in programs/pywal.nix stay the owner.
    # services.dunst.enable = true;

    # https://wiki.archlinux.org/title/NetworkManager#Set_up_PolicyKit_permissions
    home.file.".config/networkmanager-dmenu/config.ini".source =
      pkgs.runCommand "NetManagerDM.ini" { }
        ''
          ${pkgs.gnused}/bin/sed \
            -e "s|bspwm/config/rofi-themes|rofi|" \
            -e "s/pinentry =/pinentry = pinentry-qt/" \
            ${
              pkgs.fetchurl {
                url =
                  "https://raw.githubusercontent.com/gh0stzk/dotfiles/"
                  + "7fe6e5966ebcc51110855ff5e82dadc601393ae9/"
                  + "config/bspwm/config/NetManagerDM.ini";
                sha256 = "sha256-X1sucruwzSZiM3Qo3ydVZiRMX/5jjDQ+TduST8M9xU4=";
              }
            } > $out
        '';

    # home.file.".config/rofi-buku.config".text = ''
    #   #!/usr/bin/env bash
    #   _rofi () {
    #     rofi -dmenu -i -no-levenshtein-sort -width 1000 \
    #       -theme "${config.xdg.configHome}/rofi/Buku.rasi" "$@"
    #   }
    #   # display settings
    #   display_type=3
    #   max_str_width=35
    #   # keybindings
    #   switch_view="Alt+Tab"
    #   new_bookmark="Alt+n"
    #   actions="Alt+a"
    #   edit="Alt+e"
    #   delete="Alt+d"
    #   # colors
    #   help_color="#"
    # '';

    programs.btop = {
      enable = true;
      settings = {
        color_theme = "pywal";
        theme_background = false;
        presets = "proc:1:default";
      };
    };
  };

  vim = {
    programs.vim = {
      enable = true;
      packageConfigurable = pkgs.vim;
      extraConfig = ''
        set mouse=a
        set viminfo+=n~/.config/viminfo
        autocmd TextYankPost * if (v:event.operator == 'y' || v:event.operator == 'd') | silent! execute 'call system("wl-copy", @")' | endif
        nnoremap n nzzzv
        nnoremap N Nzzzv
        nnoremap <C-d> <C-d>zz
        nnoremap <C-u> <C-u>zz
        nnoremap { {zz
        nnoremap } }zz
      '';
    };
    # https://github.com/vim/vim/issues/5157
    # home.file.".local/bin/vim" = {
    #   executable = true;
    #   text = ''
    #     #!/usr/bin/env sh
    #     env -u XDG_SEAT -a vim ${config.programs.vim.package}/bin/vim "$@"
    #   '';
    # };
  };

  devenv = {
    programs.devenv = {
      enable = true;
      # From nixpkgs (cache.nixos.org), not inputs.devenv: devenv's own flake evaluates every
      # Rust crate, ~20 s of each switch, for a package that is downloaded anyway.
      # See .claude/SPEED.md.
      package = pkgs.devenv;
      settings = {
        shell = {
          prompt_prefix = false;
        };
        tui = {
          statusline = {
            enabled = false;
          };
        };
      };
    };
    # commenting this out fixed devenv $XDG bug in node (npm & bun)
    # home.file."${config.xdg.configHome}/npm/npmrc" = {
    #   force = true;
    #   text = ''
    #     prefix=$XDG_DATA_HOME/npm
    #     cache=$XDG_CACHE_HOME/npm
    #     init-module=$XDG_CONFIG_HOME/npm/config/npm-init.js
    #     logs-dir=$XDG_STATE_HOME/npm/logs
    #   '';
    # };
  };

  # automation tools
  auto = {
    home.packages = with pkgs; [
      rsync
      rclone
      jdupes
      # aria2
      # wireshark # TODO: try on other device it brok my wi-fi
      nmap
      buku # --import bookmarks.db
      # These are garbage, I aught to stick them in some python venv and be done
      yt-dlp
      gallery-dl
    ];
  };

  # git
  git = {
    home.packages = with pkgs; [
      difftastic
      lazygit
      guitar # from /pkgs/; doest crash baut laggy
      serie # crashes on nixpkgs
      gh # Github CLI
    ];
    # serie: colours from pywal, `d` shows a commit through difftastic. The whole
    # config is a wal template (config/wal/templates/custom-serie.toml) because
    # the graph lanes must be hex; text colours inside it are ANSI names. A
    # symlink, so `wal` re-colours serie without a switch.
    xdg.configFile."serie/config.toml".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.cache/wal/custom-serie.toml";
    # graph + hash only: SERIE_CONFIG_FILE=~/.config/serie/minimal.toml serie
    # (custom-serie-minimal.toml; force because it was linked by hand first)
    xdg.configFile."serie/minimal.toml" = {
      force = true;
      source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.cache/wal/custom-serie-minimal.toml";
    };

    # Terminal stand-in for the Power Tools git panel: graph, stage, commit,
    # push/pull, branches, stashes are built in. The panel's "Write" button
    # is ctrl+a in the files view: staged diff -> claude (haiku, no tools) ->
    # `git commit -e`, so the message opens in your editor before committing.
    # Replaces an empty unmanaged config.yml, hence force.
    xdg.configFile."lazygit/config.yml" = {
      force = true;
      text = builtins.toJSON {
        gui = {
          nerdFontsVersion = "3";
          showRandomTip = false;
        };
        # lazygit 0.66 renamed git.paging to the git.diffRenderers list. With
        # the old key it migrates the file in place, which fails on this
        # read-only store file, and exits 1 before drawing anything. This is
        # the shape its own migration writes.
        git.diffRenderers = [
          {
            colorArg = "always";
            command = "difft --color=always --display=inline";
          }
        ];
        customCommands = [
          {
            key = "<c-a>";
            context = "files";
            description = "Write commit message with claude (haiku), then edit";
            command = ''git diff --cached | claude -p --model haiku --tools "" --no-session-persistence "Write a concise conventional commit message (subject under 72 chars, optional short body) for this diff. Output only the message." | git commit -e -F -'';
            output = "terminal";
          }
        ];
      };
    };
    # https://home-manager.dev/manual/unstable/options.xhtml#opt-programs.git.enable
    programs.git = {
      enable = true;
      package = pkgs.gitMinimal;
      signing = {
        key = "3387826BA9F3479C5B1EC96574D232B4C78840C9";
        signByDefault = true;
      };
      settings = {
        user = {
          name = "mshnwq";
          email = "hmachnouk@proton.me";
        };
        init = {
          defaultBranch = "main";
        };
        rerere = {
          enabled = true;
        };
        tag = {
          gpgSign = true;
        };
        credential = {
          helper = "cache --timeout=36000";
        };
        core = {
          editor = "vim";
        };
        interactive = {
          diffFilter = "delta --color-only";
        };
        delta = {
          navigate = true;
        };
        merge = {
          conflictstyle = "diff3";
        };
        diff = {
          colorMoved = "default";
          external = "difft";
        };
      };
    };
  };

  # whatsapp
  zapzap = {
    programs.zapzap = {
      enable = true;
      settings = {
        notification = {
          app = true;
          show_msg = true;
          show_name = true;
          show_photo = true;
          # donation_message = false;
        };
        onboarding = {
          initial_setup_completed = true;
        };
        permissions = {
          "auto_grant\\camera" = false;
          "auto_grant\\microphone" = false;
          "auto_grant\\screen_contents" = false;
        };
        privacy = {
          webrtc_shield = false;
        };
        system = {
          scale = 100;
          wayland = true;
          confirm_on_close = false;
          download_path = "${config.home.homeDirectory}/Downloads";
          interface_language = "system";
          notificationCounter = true;
          quit_in_close = false;
          sidebar = true;
          spellCheckers = false;
          start_background = false;
          start_system = false;
          theme = "auto";
          tray_icon = true;
        };
        website = {
          open_page = false;
        };
      };
    };
    programs.which-key = {
      entries = [
        {
          key = "z";
          desc = "ZapZap";
          cmd = "QT_QPA_PLATFORM=wayland QTWEBENGINE_CHROMIUM_FLAGS=--disable-gpu zapzap";
        }
      ];
    };
  };

  # digital audio workstation
  daw = {
    home.packages = with pkgs; [
      # audacity # WAYLAND is in v4 pre release still maybe overlay it
      qpwgraph
      pulsemixer
      # bespokesynth # flatpak is better
      # lmms # from /overlays/;
      #odin2
      #vital
      #cardinal
      # ardour
    ];
  };
  # BUG: where is this?
  xdg.desktopEntries.qpwgraph = {
    name = "qpwgraph";
    exec = "qpwgraph %f";
    icon = "org.rncbc.qpwgraph";
    categories = [
      "Audio"
      "Midi"
      "X-Alsa"
      "X-Pipewire"
    ];
    type = "Application";
    startupNotify = true;
    mimeType = [
      "application/x-qpwgraph-patchbay"
    ];
  };
}
