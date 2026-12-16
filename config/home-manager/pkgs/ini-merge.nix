# ini-merge TARGET SOURCE...
#
# Merge INI files into TARGET key by key, in order: a key from a SOURCE replaces the
# same key in TARGET, every other key and section in TARGET is kept. For config files
# an app also writes (kdeglobals, keepassxc.ini), where a home-manager link would make
# the file read-only and drop the app's own keys. Section and key names keep their
# case, values are copied as raw text (Qt's quoted values survive). TARGET is created
# if missing and only rewritten when its content changes, keeping its mode.
{ writers }:
writers.writePython3Bin "ini-merge" { } ''
  import configparser
  import io
  import os
  import sys

  if len(sys.argv) < 3:
      sys.exit("usage: ini-merge TARGET SOURCE...")
  target, sources = sys.argv[1], sys.argv[2:]


  def load(path):
      p = configparser.ConfigParser(
          interpolation=None, strict=False, delimiters=("=",),
          comment_prefixes=("#",), default_section="\x00")
      p.optionxform = str
      if os.path.exists(path):
          with open(path, encoding="utf-8") as f:
              p.read_file(f)
      return p


  out = load(target)
  for source in sources:
      new = load(source)
      for section in new.sections():
          if not out.has_section(section):
              out.add_section(section)
          for key, value in new.items(section, raw=True):
              out.set(section, key, value)

  buf = io.StringIO()
  out.write(buf, space_around_delimiters=False)
  # configparser ends with a blank line; apps (KeePassXC, KDE) do not.
  text = buf.getvalue().rstrip("\n") + "\n"
  old = None
  if os.path.exists(target):
      with open(target, encoding="utf-8") as f:
          old = f.read()
  if text != old:
      tmp = target + ".tmp"
      with open(tmp, "w", encoding="utf-8") as f:
          f.write(text)
      if old is not None:
          os.chmod(tmp, os.stat(target).st_mode & 0o7777)
      os.replace(tmp, target)
''
