"""Split the tmuxp sops secret into one <session>.yaml per top-level key.

usage: tmuxp-extract.py <secret.yaml> <output dir>

Only files this script wrote (listed in <output dir>/.managed) are ever deleted.
On any problem with the secret, nothing is changed.
"""

import os
import stat
import sys
import tempfile
from pathlib import Path

import yaml


def warn(msg):
    print(f"tmuxp: {msg}", file=sys.stderr)


def write(path, text):
    # temp file + rename: atomic, and replaces the existing read-only file
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.")
    try:
        with os.fdopen(fd, "w") as f:
            f.write(text)
        os.chmod(tmp, 0o400)
        os.replace(tmp, path)
    except BaseException:
        os.unlink(tmp)
        raise


def main(secret, out):
    try:
        data = yaml.safe_load(secret.read_text())
    except FileNotFoundError:
        return warn(f"secret not found: {secret}")
    except yaml.YAMLError:
        # not printing the exception: it quotes the secret
        return warn("secret is not valid YAML, sessions left unchanged")
    if not isinstance(data, dict) or not data:
        return warn("secret is not a mapping of sessions, sessions left unchanged")

    files = {}
    for name, content in data.items():
        file = f"{name}.yaml"
        if Path(file).name != file or file.startswith("."):
            return warn(
                "a session name is not a valid filename, sessions left unchanged"
            )
        files[file] = yaml.safe_dump(content, sort_keys=False, allow_unicode=True)

    out.mkdir(parents=True, exist_ok=True)
    out.chmod(0o700)
    manifest = out / ".managed"
    if manifest.exists():
        old = set(manifest.read_text().splitlines())
    else:
        # first run: adopt what the previous script wrote (it always used 0444)
        old = {
            p.name
            for p in out.glob("*.yaml")
            if not p.is_symlink() and stat.S_IMODE(p.stat().st_mode) == 0o444
        }

    for file, text in files.items():
        write(out / file, text)
    for file in old - files.keys():
        if Path(file).name == file:
            (out / file).unlink(missing_ok=True)
    write(manifest, "".join(f"{f}\n" for f in sorted(files)))


main(Path(sys.argv[1]), Path(sys.argv[2]))
