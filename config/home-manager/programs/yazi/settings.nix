# programs/yazi/settings.nix
{
  ...
}:
{
  mgr = {
    show_hidden = false;
    show_symlink = true;
    scrolloff = 5;
  };
  preview = {
    wrap = "no";
    max_width = 800;
    max_height = 1200;
  };
  opener = {
    edit = [
      {
        run = ''$EDITOR "$@"'';
        desc = "$EDITOR";
        block = true;
        for = "unix";
      }
      {
        run = ''nvim "$@"'';
        desc = "neovim";
        block = true;
        for = "unix";
      }
    ];
    open = [
      {
        # Mpv is the nixGL wrapper from programs/mpv/default.nix; bare `mpv`
        # would not be GPU-wrapped on this non-NixOS host. Stays open because
        # image-display-duration is "inf" there.
        run = ''Mpv "$@"'';
        desc = "mpv";
        for = "unix";
        when = ''extension in ["jpeg", "jpg", "png", "gif", "webp", "bmp", "tiff", "tif", "avif", "jxl"]'';
      }
      {
        run = ''xdg-open "$@"'';
        desc = "Open";
        for = "linux";
      }
    ];
    reveal = [
      {
        run = ''xdg-open $(dirname "$1")'';
        desc = "Reveal";
        for = "linux";
      }
      {
        run = ''exiftool "$1"; echo "Press enter to exit"; read _'';
        block = true;
        desc = "Show EXIF";
        for = "unix";
      }
    ];
    extract = [
      {
        run = ''ya pub extract --list "$@"'';
        desc = "Extract here";
        for = "unix";
      }
    ];
    play = [
      {
        run = ''xdg-open "$@"'';
        desc = "Open";
        for = "linux";
      }
    ];
  };
}
