# jlib/obsidian_vault.py
"""
Which vault is this?

jupymd starts the kernel in the note's folder, so walking up to the first
directory holding `.obsidian/` finds the vault the note lives in. Set
OBSIDIAN_VAULT to override (e.g. when running a script outside any vault).
"""

import os
from typing import Optional


def vault_root(start: Optional[str] = None) -> str:
    env = os.environ.get("OBSIDIAN_VAULT")
    if env:
        return os.path.abspath(os.path.expanduser(env))
    here = os.path.abspath(start or os.getcwd())
    d = here
    while True:
        if os.path.isdir(os.path.join(d, ".obsidian")):
            return d
        parent = os.path.dirname(d)
        if parent == d:
            raise RuntimeError(
                f"No Obsidian vault above {here}: run from inside a vault, "
                "pass vault=..., or set OBSIDIAN_VAULT."
            )
        d = parent


def in_vault(path: str, vault: Optional[str] = None) -> str:
    """`path` as is if absolute, else relative to the vault."""
    path = os.path.expanduser(path)
    return path if os.path.isabs(path) else os.path.join(vault or vault_root(), path)
