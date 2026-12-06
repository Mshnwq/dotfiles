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
        run = ''$EDITOR %s'';
        desc = "$EDITOR";
        block = true;
        for = "unix";
      }
      {
        run = ''nvim %s'';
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
        run = ''Mpv %s'';
        desc = "mpv";
        for = "unix";
        when = ''extension in ["jpeg", "jpg", "png", "gif", "webp", "bmp", "tiff", "tif", "avif", "jxl"]'';
      }
      {
        run = ''xdg-open %s1'';
        desc = "Open";
        for = "linux";
      }
    ];
    reveal = [
      {
        run = ''xdg-open %d1'';
        desc = "Reveal";
        for = "linux";
      }
      {
        run = ''exiftool %s1; echo "Press enter to exit"; read _'';
        block = true;
        desc = "Show EXIF";
        for = "unix";
      }
    ];
    extract = [
      {
        run = ''ya pub extract --list %s'';
        desc = "Extract here";
        for = "unix";
      }
    ];
    play = [
      {
        run = ''xdg-open %s1'';
        desc = "Open";
        for = "linux";
      }
    ];
  };
}
