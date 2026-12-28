# programs/tmux/config.nix
{
  lib,
  config,
  ...
}:
let
  status = "set -g status-position";
in
{
  config = lib.concatStringsSep "\n" [
    ''
      # --------------------#
      #     Keybindings     #
      # --------------------#
      unbind r
      #: Reload tmux.conf
      bind r source-file ~/.config/tmux/tmux.conf \; display "Reloaded!" # quick reload

      # window spliting
      #: Split left/right, same directory
      bind-key "|" split-window -h -c "#{pane_current_path}"
      #: Split left/right, full height
      bind-key "\\" split-window -fh -c "#{pane_current_path}"
      #: Split top/bottom, same directory
      bind-key "-" split-window -v -c "#{pane_current_path}"
      #: Split top/bottom, full width
      bind-key "_" split-window -fv -c "#{pane_current_path}"

      # pane swapping ctrl + Space && shift + arrows
      #: Resize the pane down by 15
      bind -r S-Down resize-pane -D 15
      #: Resize the pane up by 15
      bind -r S-Up resize-pane -U 15
      #: Resize the pane left by 15
      bind -r S-Left resize-pane -L 15
      #: Resize the pane right by 15
      bind -r S-Right resize-pane -R 15

      # keep current path on new window
      #: New window, same directory
      bind c new-window -c "#{pane_current_path}"

      # manage
      #: Show a clock
      bind-key k clock-mode
      # a: workmux dashboard, e: workmux sidebar (programs/claude/workmux.nix)
      unbind t
      #: Choose a window from a tree
      bind-key t choose-tree -Zw
      unbind q
      #: Kill the window
      bind-key q kill-window
      unbind w
      #: Kill the pane
      bind-key w kill-pane
      #: Pull a window in as a pane, left/right
      bind j choose-window 'join-pane -h -s "%%"'
      #: Pull a window in as a pane, top/bottom
      bind J choose-window 'join-pane -s "%%"'

      # window swapping
      #: Move the window left
      bind -r "<" swap-window -d -t -1
      #: Move the window right
      bind -r ">" swap-window -d -t +1
      #: Last window
      bind Space last-window

      # navigate
      unbind ,
      unbind .
      #: Previous window
      bind-key , previous-window
      #: Next window
      bind-key . next-window

      # name
      unbind n
      #: Rename the window
      bind-key n command-prompt -I "#W" "rename-window -- '%%'"
      #: Rename the session
      bind-key b command-prompt -I "#S" "rename-session -- '%%'"

      # kill
      #: Kill the session (prompt)
      bind-key W command-prompt -I "kill-session" 
      #: Kill the tmux server (prompt)
      bind-key Q command-prompt -I "kill-server" 

      unbind C
      #: New session (prompt)
      bind-key C command-prompt -I "new-session" 
      # session swap
      #: Switch to the last session
      bind-key C-Space switch-client -l

      # Scrolling in full-screen programs without mouse support (newsboat, less, man): send arrow keys, as kitty
      # does outside tmux. Programs with mouse support still get the wheel itself, and a shell still scrolls back.
      bind -T root WheelUpPane if -F "#{||:#{pane_in_mode},#{mouse_any_flag}}" { send -M } { if -F "#{alternate_on}" { send Up } { copy-mode -e } }
      bind -T root WheelDownPane if -F "#{||:#{pane_in_mode},#{mouse_any_flag}}" { send -M } { if -F "#{alternate_on}" { send Down } { send -M } }

      # --------------------#
      #       Options       #
      # --------------------#
      # tmux 3.8 underlines the current window by default; the theme already
      # marks it with the powerline tab.
      set -g window-status-current-style default
      # Let programs send images through to kitty. A local yazi switches this on for its own pane, but one on a
      # server (ssh) can't reach this tmux, so it showed no images.
      set -g allow-passthrough all
      bind-key ! break-pane
      #: Select window 1
      bind-key '1' select-window -t 1
      #: Select window 2
      bind-key '2' select-window -t 2
      #: Select window 3
      bind-key '3' select-window -t 3
      #: Select window 4
      bind-key '4' select-window -t 4
      #: Select window 5
      bind-key '5' select-window -t 5
      #: Select window 6
      bind-key '6' select-window -t 6
      #: Select window 7
      bind-key '7' select-window -t 7
      #: Select window 8
      bind-key '8' select-window -t 8
      #: Select window 9
      bind-key '9' select-window -t 9
      #: Select window 10
      bind-key '0' select-window -t 10
      #: Toggle the status bar top/bottom
      bind-key "^" if-shell "test #{status-position} = top" "${status} bottom" "${status} top"
    ''
    (if config.tmux.server.enable then "${status} bottom" else "${status} top")
  ];
}
