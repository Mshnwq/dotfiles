# programs/mpv/scripts.nix
{
  lib,
  pkgs,
  nixGL,
  ...
}:
let
  # TODO: https://github.com/stax76/awesome-mpv#shaders
  plugins = {
    # https://github.com/tomasklaen/uosc
    uosc = {
      # https://github.com/tomasklaen/uosc/blob/main/src/uosc.conf
      opts = ''
        controls=menu,items,<has_many_audio>audio,<has_many_video>video,<has_many_edition>editions,<stream>stream-quality,gap,space,space,${onDemandButtons}<video,audio>toggle:group:session@syncplay?Watch in two windows (y),<video,audio>speed,loop-file
        timeline_style=bar
        timeline_size=20
        #color=
        #progress=never how off on full screen?
        progress=always
        controls_size=24
        volume_size=30
        speed_persistency=windowed
        menu_type_to_search=no
        window_border_size=1
        font_scale=1
        text_border=1.2
        border_radius=4
        opacity=slider=0.5,slider_gauge=0.5,speed=0.3
        animation_duration=100
        flash_duration=10
        proximity_in=40
        proximity_out=120
        destination_time=total
        buffered_time_threshold=0
        autohide=yes
        pause_indicator=manual
        stream_quality_options=720,480,360,240,144
        adjust_osd_margins=yes
        disable_elements=window_border,top_bar,audio_indicator,pause_indicator
      '';
    };

    # https://github.com/po5/thumbfast
    thumbfast = {
      opts = ''
        quit_after_inactivity=0
        max_height=200
        max_width=200
        overlay_id=42
        spawn_first=no
      '';
    };

    # https://github.com/mfcc64/mpv-scripts
    visualizer = {
      script = [
        {
          url = "https://raw.githubusercontent.com/mfcc64/mpv-scripts/master/visualizer.lua";
          hash = "sha256-l4gyed5seiXDOFp8UhGNpwUowmSpU6HXGqwRBwtJFG0=";
          # visualizer-overlay.patch: `overlay` option + Ctrl+V (shift+ctrl+v) to
          # blend the visualizer over the album art instead of replacing it; and
          # without the art, black keyed out to alpha (see `background` in default.nix).
          postPatch = ''
            substituteInPlace visualizer.lua \
              --replace 'local cycle_key = "c"' 'local cycle_key = "V"'
            patch -p1 < ${./visualizer-overlay.patch}
          '';
        }
      ];
      opts = ''
        overlay=no
        name=avectorscope
        #mode=noalbumart
        mode=novideo
        quality=low
        height=12
      '';
    };

    # https://github.com/Ajatt-Tools/mpvacious
    subs2srs = {
      # Off until asked for (ondemand.lua): `a`, then `a` again for its menu.
      onDemand = {
        package = pkgs.mpvScripts.mpvacious;
        key = "a";
        icon = "school";
      };
      # https://github.com/Ajatt-Tools/mpvacious/blob/master/mpvacious/config/default_config.conf
      opts = ''
        ankiconnect_url=127.0.0.1:8765
        # https://github.com/alyssabedard/mpv2anki/blob/master/docs/note_types/basic/Sentence%20Mining.apkg
        model_name=mpv2anki
        sentence_field=Translation
        audio_field=SentenceAudio
        image_field=Screenshot
        secondary_field=Sentence
        use_forvo=no
        secondary_sub_auto_load=yes
        secondary_sub_lang=eng,en
        # Default binding to cycle this value: Ctrl+v.
        secondary_sub_visibility=auto
      '';
    };

    # https://github.com/Ajatt-Tools/videoclip
    videoclip = {
      # Off until asked for (ondemand.lua): `c`, then `c` again for its menu.
      onDemand = {
        package = pkgs.mpvScripts.videoclip;
        key = "c";
        icon = "content_cut";
      };
      opts = ''
        audio_format=aac
        audio_bitrate=128k
        litterbox=no
      '';
    };

    # https://github.com/CogentRedTester/mpv-scripts/blob/master/cycle-commands.lua
    cycle-commands = {
      script = [
        {
          url = "https://raw.githubusercontent.com/CogentRedTester/mpv-scripts/refs/heads/master/cycle-commands.lua";
          hash = "sha256-v1MvoYZvF6NBJ7vv8Y3csHE+T4wX4ub6f6CNLhKt/00=";
        }
      ];
      opts = "";
    };

    # https://github.com/pvpscript/mpv-video-splice
    # mpv-splice = {
    #   script = [
    #     {
    #       url = "https://raw.githubusercontent.com/pvpscript/mpv-video-splice/refs/heads/master/mpv-splice.lua";
    #       hash = "sha256-4/CdPgmn0hwLdnDoHmKIVE71pcveuY1I9ZSJNQqOTk4=";
    #     }
    #   ];
    #   opts = "";
    # };
    # https://github.com/CogentRedTester/mpv-sub-select
    # https://github.com/oltodosel/interSubs
  };

  mkScriptFiles =
    plugins:
    lib.foldl' (
      acc: pluginName:
      let
        plugin = plugins.${pluginName};
        hasScript = plugin ? script;
      in
      if !hasScript then
        acc
      else
        let
          scriptList =
            if builtins.isList plugin.script then plugin.script else [ plugin.script ];
        in
        acc
        // lib.listToAttrs (
          map (
            scriptDef:
            let
              fileName = builtins.baseNameOf scriptDef.url;
              scriptSource = pkgs.fetchurl (removeAttrs scriptDef [ "postPatch" ]);
              patchedScript =
                if scriptDef ? postPatch then
                  pkgs.runCommand fileName { } ''
                    cp ${scriptSource} ${fileName}
                    chmod +w ${fileName}
                    ${scriptDef.postPatch}
                    cp ${fileName} $out
                  ''
                else
                  scriptSource;
            in
            lib.nameValuePair ".config/mpv/scripts/${fileName}" {
              source = patchedScript;
            }
          ) scriptList
        )
    ) { } (builtins.attrNames plugins);
  # Scripts NOT passed to mpv at startup (keep them out of programs.mpv.scripts):
  # ondemand.lua loads one into the running window when its key or uosc button
  # is pressed. Keyed by the script's own name, which is what mpv calls it.
  onDemand = lib.mapAttrs' (
    _: plugin:
    let
      inherit (plugin.onDemand) package key icon;
    in
    lib.nameValuePair package.scriptName {
      path = "${package}/share/mpv/scripts/${package.scriptName}";
      inherit key icon;
    }
  ) (lib.filterAttrs (_: plugin: plugin ? onDemand) plugins);

  # One uosc toggle per script, shown for video and audio (not images). It lights
  # up once the script is on; ondemand.lua owns the `ondemand-<name>` state.
  onDemandButtons = lib.concatStrings (
    lib.mapAttrsToList (
      name: s: "<video,audio>toggle:${s.icon}:ondemand-${name}@ondemand?${name} (${s.key}),"
    ) onDemand
  );

  # Watch the open file in two synced windows (syncplay.lua).
  mpv-syncplay = pkgs.writeShellApplication {
    name = "mpv-syncplay";
    bashOptions = [ "pipefail" ];
    runtimeInputs = [
      # For the second window: uosc, but not the other packaged scripts. Without
      # this it is the bare mpv that a running one puts first in our PATH.
      (nixGL (pkgs.mpv.override { scripts = [ pkgs.mpvScripts.uosc ]; }))
    ]
    ++ (with pkgs; [
      syncplay-nogui
      util-linux # flock, setpriv
      findutils # xargs
      coreutils
    ]);
    runtimeEnv = {
      # The interpreter syncplay itself is built for.
      SYNCPLAY_PYTHON = pkgs.python3.interpreter;
      SYNCPLAY_ATTACH = ./syncplay-attach.py;
    };
    text = lib.removePrefix "#!/usr/bin/env bash\n" (builtins.readFile ./mpv-syncplay.sh);
  };

  mkScriptOpts =
    plugins:
    lib.mapAttrs' (
      name: plugin:
      lib.nameValuePair ".config/mpv/script-opts/${name}.conf" { text = plugin.opts; }
    ) (lib.filterAttrs (_: plugin: plugin ? opts) plugins);
in
{
  files = lib.mkMerge [
    (mkScriptFiles plugins)
    (mkScriptOpts plugins)
    {
      ".config/mpv/scripts/ondemand.lua".source = ./ondemand.lua;
      ".config/mpv/scripts/transparency.lua".source = ./transparency.lua;
      ".config/mpv/scripts/syncplay.lua".source = ./syncplay.lua;
      ".config/mpv/script-opts/syncplay.conf".text = ''
        helper=${lib.getExe mpv-syncplay}
      '';
      ".config/mpv/script-opts/ondemand.json".text = builtins.toJSON (
        lib.mapAttrs (_: s: { inherit (s) path key; }) onDemand
      );
    }
  ];
}
