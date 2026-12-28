# programs/obsidian/plugins.nix
{
  lib,
  pkgs,
  config,
  jupyterPython,
  ...
}:
let
  # Versions and hashes live in plugins.json. Don't edit them by hand: run
  # ./update-plugins.py (see OBSIDIAN.md). This file keeps what is yours to
  # decide: which plugins exist and their settings.
  sources = lib.importJSON ./plugins.json;

  # Fetches manifest.json/main.js/(optional) styles.css from a GitHub release
  # and assembles them into the directory layout Obsidian expects for a
  # community plugin. `hashes.styles` presence decides whether styles.css is
  # fetched/copied at all; `versionPrefix` only decorates the derivation name.
  mkPlugin =
    attr:
    let
      inherit (sources.${attr})
        repo
        version
        pname
        hashes
        ;
      versionPrefix = sources.${attr}.versionPrefix or "";
      fetchAsset =
        name: hash:
        pkgs.fetchurl {
          url = "https://github.com/${repo}/releases/download/${version}/${name}";
          inherit hash;
        };
      manifestJson = fetchAsset "manifest.json" hashes.manifest;
      mainJs = fetchAsset "main.js" hashes.main;
      hasStyles = hashes ? styles;
      stylesCss = if hasStyles then fetchAsset "styles.css" hashes.styles else null;
    in
    pkgs.stdenvNoCC.mkDerivation {
      inherit pname;
      version = "${versionPrefix}${version}";
      dontUnpack = true;
      installPhase = ''
        runHook preInstall
        mkdir -p $out
        cp ${mainJs} $out/main.js
        cp ${manifestJson} $out/manifest.json
        ${lib.optionalString hasStyles "cp ${stylesCss} $out/styles.css"}
        runHook postInstall
      '';
    };
in
{
  advancedUri = {
    pkg = mkPlugin "advancedUri";
    settings = {
      "openFileOnWrite" = true;
      "openDailyInNewPane" = false;
      "openFileOnWriteInNewPane" = false;
      "openFileWithoutWriteInNewPane" = true;
      "idField" = "id";
      "useUID" = false;
      "addFilepathWhenUsingUID" = false;
      "includeVaultName" = true;
      "vaultParam" = "name";
      "linkFormats" = [
        {
          "name" = "Markdown";
          "format" = "[{{name}}]({{uri}})";
        }
      ];
    };
  };

  # https://excalidraw-obsidian.online/
  excalidraw = {
    pkg = mkPlugin "excalidraw";
  };

  nodeFactor = {
    pkg = mkPlugin "nodeFactor";
    # still figuring it out
    settings = {
      "fwdMultiplier" = 2;
      "fwdTree" = false;
      "bwdMultiplier" = 4;
      "lettersPerWt" = 0;
      "manual" = [ ];
    };
  };

  dataView = {
    pkg = mkPlugin "dataView";
    settings = {
      "renderNullAs" = "\\-";
      "taskCompletionTracking" = false;
      "taskCompletionUseEmojiShorthand" = false;
      "taskCompletionText" = "completion";
      "taskCompletionDateFormat" = "yyyy-MM-dd";
      "recursiveSubTaskCompletion" = false;
      "warnOnEmptyResult" = true;
      "refreshEnabled" = true;
      "refreshInterval" = 2500;
      "defaultDateFormat" = "MMMM dd, yyyy";
      "defaultDateTimeFormat" = "h:mm a - MMMM dd, yyyy";
      "maxRecursiveRenderDepth" = 4;
      "tableIdColumnName" = "File";
      "tableGroupColumnName" = "Group";
      "showResultCount" = true;
      "allowHtml" = true;
      "inlineQueryPrefix" = "=";
      "inlineJsQueryPrefix" = "$=";
      "inlineQueriesInCodeblocks" = true;
      "enableInlineDataview" = true;
      "enableDataviewJs" = true;
      "enableInlineDataviewJs" = true;
      "prettyRenderInlineFields" = true;
      "prettyRenderInlineFieldsInLivePreview" = true;
      "dataviewJsKeyword" = "dataviewjs";
    };
  };

  # https://github.com/johansan/notebook-navigator#8-custom-hotkeys
  notebookNavigator = {
    pkg = mkPlugin "notebookNavigator";
    # ensure it matches in sops.secrets.notebook-navigator.path
    #
    # This is a sops secret, so the file is absent whenever sops has not decrypted
    # it yet: a first switch on a new machine, a VM without the age key, or the
    # dummy-secrets path (ENABLE_SOPS unset). Reading it unguarded aborts the whole
    # evaluation, so fall back to {} and let the plugin use its own defaults.
    settings =
      let
        settingsFile = "${config.xdg.configHome}/obsidian-notebook-navigator.json";
      in
      if builtins.pathExists settingsFile then
        builtins.fromJSON (builtins.readFile settingsFile)
      else
        { };
  };

  styleSettings = {
    pkg = mkPlugin "styleSettings";
  };

  # https://aitorllamas.com/obsidian-lovely-bases/
  lovelyBases = {
    pkg = mkPlugin "lovelyBases";
  };

  omnisearch = {
    pkg = mkPlugin "omnisearch";
    settings = {
      "useCache" = true;
      "hideExcluded" = true;
      "recencyBoost" = "0";
      "downrankedFoldersFilters" = [ ];
      "ignoreDiacritics" = true;
      "ignoreArabicDiacritics" = false;
      "indexedFileTypes" = [ ];
      "displayTitle" = "";
      "PDFIndexing" = false;
      "officeIndexing" = false;
      "imagesIndexing" = false;
      "aiImageIndexing" = false;
      "unsupportedFilesIndexing" = "default";
      "splitCamelCase" = false;
      "vimLikeNavigationShortcut" = false;
      "ribbonIcon" = true;
      "showExcerpt" = true;
      "maxEmbeds" = 5;
      "renderLineReturnInExcerpts" = true;
      "showCreateButton" = false;
      "highlight" = true;
      "showPreviousQueryResults" = true;
      "simpleSearch" = false;
      "tokenizeUrls" = false;
      "fuzziness" = "1";
      "weightBasename" = 10;
      "weightDirectory" = 7;
      "weightH1" = 6;
      "weightH2" = 5;
      "weightH3" = 4;
      "weightUnmarkedTags" = 2;
      "weightCustomProperties" = [ ];
      "httpApiEnabled" = false;
      "httpApiPort" = "51361";
      "httpApiNotice" = true;
      "welcomeMessage" = "1.21.0";
      "verboseLogging" = false;
      "DANGER_httpHost" = null;
      "DANGER_forceSaveCache" = false;
    };
  };

  calendar = {
    pkg = mkPlugin "calendar";
    settings = {
      "shouldConfirmBeforeCreate" = true;
      "weekStart" = "locale";
      "wordsPerDot" = 250;
      "showWeeklyNote" = false;
      "weeklyNoteFormat" = "";
      "weeklyNoteTemplate" = "";
      "weeklyNoteFolder" = "";
      "localeOverride" = "system-default";
    };
  };

  metaBind = {
    pkg = mkPlugin "metaBind";
    settings = {
      "devMode" = false;
      "ignoreCodeBlockRestrictions" = false;
      "preferredDateFormat" = "YYYY-MM-DD";
      "firstWeekday" = {
        "index" = 1;
        "name" = "Sunday";
        "shortName" = "Su";
      };
      "syncInterval" = 200;
      "enableJs" = false;
      "viewFieldDisplayNullAsEmpty" = false;
      "enableSyntaxHighlighting" = true;
      "enableEditorRightClickMenu" = true;
      "inputFieldTemplates" = [ ];
      "buttonTemplates" = [ ];
      "excludedFolders" = [
        "_templates"
      ];
    };
  };

  jsEngine = {
    pkg = mkPlugin "jsEngine";
  };

  # Local: command "Toggle editor transparency" (see ./editor-transparency).
  # No settings here on purpose, so it can save its on/off state per vault.
  editorTransparency = {
    pkg = pkgs.runCommandLocal "editor-transparency" { } ''
      cp -r ${./editor-transparency} $out
    '';
  };

  # Local: scrolls the note along with Neovim (see ./nvim-sync).
  nvimSync = {
    pkg = pkgs.runCommandLocal "nvim-sync" { } ''
      cp -r ${./nvim-sync} $out
    '';
  };

  # Local: loads `deferred` (plugin entries, in order) after the layout is ready
  # (see ./lazy-loader). Only used with obsidian.lazyLoad.enable.
  lazyLoader = deferred: {
    pkg = pkgs.runCommandLocal "lazy-loader" { nativeBuildInputs = [ pkgs.jq ]; } ''
      cp -r ${./lazy-loader} $out
      chmod -R u+w $out
      ids=$(jq -c -s 'map(.id)' ${
        lib.concatMapStringsSep " " (p: "${p.pkg}/manifest.json") deferred
      })
      substituteInPlace $out/main.js --replace-fail '@pluginIds@' "$ids"
    '';
  };

  shikiHighlighter = {
    pkg = mkPlugin "shikiHighlighter";
    settings = {
      "disabledLanguages" = [
        # jupymd renders (and runs) these
        "python"
        "py"
      ];
      "customThemeFolder" = "";
      "customLanguageFolder" = "";
      "darkTheme" = "obsidian-theme";
      "lightTheme" = "obsidian-theme";
      "preferThemeColors" = true;
      "inlineHighlighting" = true;
      "ecDefaultShowLineNumbers" = false;
      "ecDefaultWrap" = false;
      "ecDefaultFrame" = "none";
    };
  };

  collapsibleCodeBlocks = {
    pkg = mkPlugin "collapsibleCodeBlocks";
    settings = {
      "defaultCollapsed" = false;
      "collapseIcon" = ">";
      "expandIcon" = "<";
      "enableHorizontalScroll" = true;
      # have first line be context and highlight it with ```lang {1}
      "collapsedLines" = 1;
      "buttonAlignment" = "left";
      "transparentButton" = false;
    };
  };

  metadataHider = {
    pkg = mkPlugin "metadataHider";
    settings = {
      "autoFold" = true;
      "hideEmptyEntry" = true;
      "hideEmptyEntryInSideDock" = false;
      "propertiesVisible" = "";
      "propertyHideAll" = "hide";
      "entries" = [ ];
    };
  };

  frontmatterViewmode = {
    pkg = mkPlugin "frontmatterViewmode";
    settings = {
      "autoFold" = true;
      "hideEmptyEntry" = true;
      "hideEmptyEntryInSideDock" = false;
      "propertiesVisible" = "";
      "propertyHideAll" = "hide";
      "entries" = [ ];
    };
  };

  jupymd = {
    # 2.0 claims python/bash/js/ts/rust/julia/r fences; shiki already owns
    # them and Obsidian 1.15 refuses duplicates, failing the whole plugin.
    # Keep jupymd to python/py (its 1.7 behaviour); shiki skips those two.
    # Minified code: on a jupymd bump --replace-fail breaks the build.
    pkg = (mkPlugin "jupymd").overrideAttrs (old: {
      postInstall = (old.postInstall or "") + ''
        chmod u+w $out/main.js
        substituteInPlace $out/main.js --replace-fail \
          'registerNotebookCodeBlockProcessor(n){let r=n.trim().toLowerCase();' \
          'registerNotebookCodeBlockProcessor(n){let r=n.trim().toLowerCase();if(r!=="python"&&r!=="py")return;'
      '';
    });
    settings = {
      "autoSync" = false;
      "bidirectionalSync" = false;
      "autoConvertToNotebookOnRun" = true;
      # 2.0 renamed pythonInterpreter. Env with jupytext, jupyter_client,
      # ipykernel and jlib: see default.nix.
      "toolingPython" = jupyterPython;
      "notebookEditorCommand" = "jupyter-lab";
      "enableCodeBlocks" = true; # python/py only, see pkg above
    };
  };

  templater = {
    pkg = mkPlugin "templater";
    # Schema v2 (Templater 2.27). Without data_version it re-migrates on every
    # start (read-only data.json) and shows the "device-local" notice.
    # trigger_on_file_creation, enable_startup_templates and
    # enable_system_commands are device-local now (Obsidian localStorage):
    # toggle them once per vault in Templater's settings.
    settings = {
      "data_version" = 2;
      "command_timeout" = 5;
      "templates_folder" = "_templates/templater";
      "templates_pairs" = [ ];
      "trigger_on_file_creation_mode" = "folder"; # was enable_folder_templates
      "only_trigger_for_matching_files" = false;
      "auto_jump_to_cursor" = false;
      "jump_to_cursor_after_file_name" = false;
      "shell_path" = "";
      "user_scripts_folder" = "";
      "folder_templates" = [ ];
      "file_templates" = [ ];
      "syntax_highlighting" = true;
      "syntax_highlighting_mobile" = false;
      "enabled_templates_hotkeys" = [ ];
      "startup_templates" = [ ];
      "intellisense_render" = "1";
      "ignore_folders_on_creation" = [ ];
    };
  };

  # https://publish.obsidian.md/tasks/Introduction
  tasks = {
    pkg = mkPlugin "tasks";
    settings = {
      "presets" = {
        "this_file" = "path includes {{query.file.path}}";
        "this_folder" = "folder includes {{query.file.folder}}";
        "this_folder_only" =
          "filter by function task.file.folder === query.file.folder";
        "this_root" = "root includes {{query.file.root}}";
        "hide_date_fields" =
          "hide due date\nhide scheduled date\nhide start date\nhide created date\nhide done date\nhide cancelled date";
        "hide_non_date_fields" =
          "hide id\nhide depends on\nhide recurrence rule\nhide on completion\nhide priority";
        "hide_query_elements" =
          "hide toolbar\nhide postpone button\nhide edit button\nhide backlinks";
        "hide_everything" =
          "preset hide_date_fields\npreset hide_non_date_fields\npreset hide_query_elements";
        "this_recurring" =
          "hide toolbar\nhappens on or before today\nnot done\nshort mode\nhide recurrence rule\nhide scheduled date\nhide postpone button\nhide edit button\nhide backlink";
        "this_today_daily" =
          "hide toolbar\nhide edit button\nfilter by function task.file.property('tags').contains('#daily')\nfilter by function task.file.property('date') === new Date().toLocaleDateString('en-CA')";
        "this_older_daily" =
          "not done\nhide toolbar\nhide edit button\nfilter by function task.file.property('tags').contains('#daily')\nfilter by function task.file.property('date') < new Date().toLocaleDateString('en-CA')";
      };
      "globalQuery" = "";
      "globalFilter" = "";
      "removeGlobalFilter" = false;
      "taskFormat" = "tasksPluginEmoji";
      "setCreatedDate" = false;
      "setDoneDate" = true;
      "setCancelledDate" = false;
      "autoSuggestInEditor" = true;
      "autoSuggestMinMatch" = 0;
      "autoSuggestMaxItems" = 20;
      "provideAccessKeys" = true;
      "useFilenameAsScheduledDate" = false;
      "filenameAsScheduledDateFormat" = "";
      "filenameAsDateFolders" = [ ];
      "recurrenceOnNextLine" = true;
      "removeScheduledDateOnRecurrence" = false;
      "searchResults" = {
        "taskCountLocation" = "top";
      };
      "statusSettings" = {
        "coreStatuses" = [
          {
            "symbol" = " ";
            "name" = "Todo";
            "nextStatusSymbol" = "x";
            "availableAsCommand" = true;
            "type" = "TODO";
          }
          {
            "symbol" = "x";
            "name" = "Done";
            "nextStatusSymbol" = " ";
            "availableAsCommand" = true;
            "type" = "DONE";
          }
        ];
        "customStatuses" = [
          {
            "symbol" = "/";
            "name" = "In Progress";
            "nextStatusSymbol" = "x";
            "availableAsCommand" = true;
            "type" = "IN_PROGRESS";
          }
          {
            "symbol" = "-";
            "name" = "Cancelled";
            "nextStatusSymbol" = " ";
            "availableAsCommand" = true;
            "type" = "CANCELLED";
          }
        ];
      };
      "isShownInEditModal" = {
        "priority" = true;
        "recurrence" = true;
        "due" = true;
        "scheduled" = true;
        "start" = true;
        "before_this" = true;
        "after_this" = true;
        "status" = true;
        "created" = true;
        "done" = true;
        "cancelled" = true;
      };
      "features" = {
        "INTERNAL_TESTING_ENABLED_BY_DEFAULT" = true;
      };
      "generalSettings" = { };
      "headingOpened" = {
        "Core Statuses" = true;
        "Custom Statuses" = true;
      };
      "debugSettings" = {
        "ignoreSortInstructions" = false;
        "showTaskHiddenData" = false;
        "recordTimings" = false;
      };
      "loggingOptions" = {
        "minLevels" = {
          "" = "info";
          "tasks" = "info";
          "tasks.Cache" = "info";
          "tasks.Events" = "info";
          "tasks.File" = "info";
          "tasks.Query" = "info";
          "tasks.Task" = "info";
        };
      };
    };
  };

  # https://tasknotes.dev/
  tasknotes = {
    pkg = mkPlugin "tasknotes";
  };

  # https://github.com/vrtmrz/obsidian-livesync
  liveSync = {
    pkg = mkPlugin "liveSync";
  };

  # https://github.com/Vinzent03/obsidian-git
  # https://publish.obsidian.md/git-doc/Start+here
  git = {
    pkg = mkPlugin "git";
  };
}
