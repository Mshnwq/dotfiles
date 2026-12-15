# programs/yazi/plugins.nix
{
  pkgs,
  inputs,
  ...
}:
let
  yazi-plugins = pkgs.fetchFromGitHub {
    owner = "yazi-rs";
    repo = "plugins";
    rev = "03cdd4b5b15341b3c0d0f4c850d633fadd05a45f";
    hash = "sha256-5dMAJ6W/L66XuH4CCwRRFpKSLy0ZDFIABAYleFX0AsQ=";
  };
  yazi-plugins-aa = pkgs.fetchFromGitHub {
    owner = "AminurAlam";
    repo = "yazi-plugins";
    rev = "1d28640882b13d5724c6225f22ef999da458bf9d";
    hash = "sha256-iE1UFF7U/yRABOucDMPYyncm0VTCpNBgRQy+GoyXM1Y=";
  };
in
{
  plugins = {
    # `_`: relative symlink that also resolves the source's folder (Yazi's own
    # `link --relative` gives ../../../../home/... paths when /home is a symlink)
    relative-link = {
      source = ./relative-link.yazi;
      defaultEnable = true;
      keymap = [
        {
          on = "_";
          run = "plugin relative-link";
          desc = "Symlink the relative path of yanked files";
        }
      ];
    };
    preview-epub = {
      source = "${yazi-plugins-aa}/preview-epub.yazi";
      defaultEnable = false;
      settings = {
        plugin = {
          prepend_preloaders = [
            {
              url = "*.epub";
              run = "preview-epub";
            }
          ];
          prepend_previewers = [
            {
              url = "*.epub";
              run = "preview-epub";
            }
          ];
        };
      };
    };
    mediainfo = {
      source = pkgs.yaziPlugins.mediainfo; # supports Yazi 26.5.6 to 26.9.1
      defaultEnable = false;
      settings = {
        plugin = {
          prepend_preloaders = [
            {
              mime = "{audio,video}/*";
              run = "mediainfo";
            }
          ];
          prepend_previewers = [
            {
              mime = "{audio,video}/*";
              run = "mediainfo";
            }
          ];
        };
        opener = {
          play = [
            {
              run = ''mediainfo %s1; echo "Press enter to exit"; read _'';
              block = true;
              desc = "Show media info";
              for = "unix";
            }
          ];
        };
      };
    };
    zoom = {
      source = "${yazi-plugins}/zoom.yazi";
      defaultEnable = false;
      keymap = [
        {
          on = "+";
          run = "plugin zoom 1";
          desc = "Zoom in hovered file";
        }
        {
          on = "-";
          run = "plugin zoom -1";
          desc = "Zoom out hovered file";
        }
      ];
    };
    dupes = {
      source = pkgs.yaziPlugins.dupes;
      #source = pkgs.fetchFromGitHub {
      #  owner = "mshnwq";
      #  repo = "dupes.yazi";
      #  rev = "588cea4";
      #  hash = "sha256-0XJUQ3O68vQIWauRctlnbhM3YEbY1fyih6WYDCk8rjw=";
      #};
      defaultEnable = false;
      initLua = ''
        th.dupes = th.dupes or {}
        th.dupes.mark_style = ui.Style():fg("blue")
        th.dupes.mark_sign = "X"
        require("dupes"):setup({
        	save_op = false,
        	profiles = {
        		interactive = {
        			args = { "-r" },
        		},
        		apply = {
        			args = { "-r", "-N", "-d" },
        			save_op = true,
        		},
        	},
        })
      '';
      keymap = [
        {
          on = [
            "<A-j>"
            "i"
          ];
          run = "plugin dupes interactive";
          desc = "Run dupes interactive";
        }
        {
          on = [
            "<A-j>"
            "o"
          ];
          run = "plugin dupes override";
          desc = "Run dupes override";
        }
        {
          on = [
            "<A-j>"
            "d"
          ];
          run = "plugin dupes dry";
          desc = "Run dupes dry";
        }
        {
          on = [
            "<A-j>"
            "a"
          ];
          run = "plugin dupes apply";
          desc = "Run dupes apply";
        }
        {
          on = [
            ","
            "j"
          ];
          run = "plugin dupes order";
          desc = "Dupes: jdupes order";
        }
        {
          on = [
            ","
            "J"
          ];
          run = "plugin dupes 'order --reverse'";
          desc = "Dupes: jdupes order, sets reversed";
        }
      ];
    };
    jump-to-char = {
      source = "${yazi-plugins}/jump-to-char.yazi";
      defaultEnable = false;
      keymap = [
        {
          on = "f";
          run = "plugin jump-to-char";
          desc = "Jump to char";
        }
      ];
    };
    relative-motions = {
      # Upstream (latest commit, 2025-07) still calls ya.mgr_emit, which Yazi 26.9.1 removed
      source = pkgs.applyPatches {
        name = "relative-motions.yazi";
        src = pkgs.fetchFromGitHub {
          owner = "dedukun";
          repo = "relative-motions.yazi";
          rev = "a603d9ea924dfc0610bcf9d3129e7cba605d4501";
          hash = "sha256-9i6x/VxGOA3bB3FPieB7mQ1zGaMK5wnMhYqsq4CvaM4=";
        };
        postPatch = "substituteInPlace main.lua --replace-fail 'ya.mgr_emit(' 'ya.emit('";
      };
      initLua = ''
        require("relative-motions"):setup({ show_numbers = "none", show_motion = true })
      '';
      defaultEnable = false;
      keymap = [
        {
          on = [ "1" ];
          run = "plugin relative-motions 1";
          desc = "Move in relative steps";
        }
        {
          on = [ "2" ];
          run = "plugin relative-motions 2";
          desc = "Move in relative steps";
        }
        {
          on = [ "3" ];
          run = "plugin relative-motions 3";
          desc = "Move in relative steps";
        }
        {
          on = [ "4" ];
          run = "plugin relative-motions 4";
          desc = "Move in relative steps";
        }
        {
          on = [ "5" ];
          run = "plugin relative-motions 5";
          desc = "Move in relative steps";
        }
        {
          on = [ "6" ];
          run = "plugin relative-motions 6";
          desc = "Move in relative steps";
        }
        {
          on = [ "7" ];
          run = "plugin relative-motions 7";
          desc = "Move in relative steps";
        }
        {
          on = [ "8" ];
          run = "plugin relative-motions 8";
          desc = "Move in relative steps";
        }
        {
          on = [ "9" ];
          run = "plugin relative-motions 9";
          desc = "Move in relative steps";
        }
      ];
    };
    projects = {
      source = pkgs.fetchFromGitHub {
        owner = "Mshnwq";
        repo = "projects.yazi";
        rev = "ea47b5d1d780366ff68af40f4d44c71f4024d036";
        hash = "sha256-ijxbgGZKGbBckfCcg340RvklQa8m5RcSDbcNHWSNXEI=";
      };
      initLua = ''
        require("projects"):setup({
        	save = {
        		method = "yazi",
        	},
        	last = {
        		update_after_save = false,
        		update_after_load = false,
        		update_before_quit = true,
        		load_after_start = false,
        	},
        })
      '';
      defaultEnable = false;
      keymap = [
        {
          on = [
            "R"
            "s"
          ];
          run = "plugin projects save";
          desc = "Save current project";
        }
        {
          on = [
            "R"
            "l"
          ];
          run = "plugin projects load";
          desc = "Load project";
        }
        {
          on = [
            "R"
            "L"
          ];
          run = "plugin projects load_last";
          desc = "Load last project";
        }
        {
          on = [
            "R"
            "d"
          ];
          run = "plugin projects delete";
          desc = "Delete project";
        }
        {
          on = [
            "R"
            "D"
          ];
          run = "plugin projects delete_all";
          desc = "Delete all projects";
        }
        {
          on = [
            "R"
            "t"
          ];
          run = "plugin projects 'load tmux'";
          desc = "Load the 'tmux' project";
        }
      ];
    };
    restore = {
      source = pkgs.fetchFromGitHub {
        owner = "boydaihungst";
        repo = "restore.yazi";
        rev = "6395e52b3af3a8832f0249970a168c41fb92b31b";
        hash = "sha256-HfXhYe3XPKkd/ivpQB85EsZyvLiflJE0tRNGVid2A9A=";
      };
      defaultEnable = false;
      keymap = [
        {
          on = "u";
          run = "plugin restore";
          desc = "Restore last deleted files/folders";
        }
      ];
    };
    yamb = {
      source = pkgs.fetchFromGitHub {
        owner = "h-hg";
        repo = "yamb.yazi";
        rev = "971b85862a1a2c5b8133da88b0dd4569adff296e";
        hash = "sha256-pbwKj4NuIiBMyuRVtbOYWBREZbyg1mKLoCWIAkxrygc=";
      };
      initLua = ''
        require("yamb"):setup({
        	jump_notify = true,
        	cli = "fzf",
        	keys = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ",
        	path = ((os.getenv("YAZI_CONFIG_HOME") or (os.getenv("HOME") .. "/.config/yazi")) .. "/bookmark"),
        })
      '';
      defaultEnable = false;
      keymap = [
        {
          on = [
            "<A-b>"
            "s"
          ];
          run = "plugin yamb save";
          desc = "Add bookmark";
        }
        {
          on = [
            "<A-b>"
            "G"
          ];
          run = "plugin yamb jump_by_key";
          desc = "Jump bookmark by key";
        }
        {
          on = [
            "<A-b>"
            "g"
          ];
          run = "plugin yamb jump_by_fzf";
          desc = "Jump bookmark by fzf";
        }
        {
          on = [
            "<A-b>"
            "D"
          ];
          run = "plugin yamb delete_by_key";
          desc = "Delete bookmark by key";
        }
        {
          on = [
            "<A-b>"
            "d"
          ];
          run = "plugin yamb delete_by_fzf";
          desc = "Delete bookmark by fzf";
        }
        {
          on = [
            "<A-b>"
            "A"
          ];
          run = "plugin yamb delete_all";
          desc = "Delete all bookmarks";
        }
        {
          on = [
            "<A-b>"
            "R"
          ];
          run = "plugin yamb rename_by_key";
          desc = "Rename bookmark by key";
        }
        {
          on = [
            "<A-b>"
            "r"
          ];
          run = "plugin yamb rename_by_fzf";
          desc = "Rename bookmark by fzf";
        }
      ];
    };
  };
}
