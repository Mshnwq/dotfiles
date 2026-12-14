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
      package = inputs.devenv.packages.x86_64-linux.devenv;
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
