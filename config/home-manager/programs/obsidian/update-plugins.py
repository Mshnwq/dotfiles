#!/usr/bin/env python3
"""Check and update the Obsidian plugin pins in plugins.json. See OBSIDIAN.md.

  update-plugins.py                      what has a newer release (default: check)
  update-plugins.py update [NAME...]     pin the latest release (all, or just NAME)
  update-plugins.py add OWNER/REPO       pin a new plugin, print the Nix to paste

`check` downloads nothing but each latest manifest.json. `update` and `add` use
`nix store prefetch-file`, so the files are already in the store when you build.
Only plugins.json is written; review it with `git diff`, then build and switch.

GitHub allows 60 anonymous API calls an hour, one per plugin per run. Export
GITHUB_TOKEN to raise that to 5000.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
ASSETS = {"manifest": "manifest.json", "main": "main.js", "styles": "styles.css"}
REQUIRED = ("manifest", "main")


def vtuple(v):
    return tuple(int(x) for x in re.findall(r"\d+", v)[:3])


def http(url, api=False):
    headers = {"User-Agent": "obsidian-plugin-updater"}
    if api:
        headers["Accept"] = "application/vnd.github+json"
        if os.environ.get("GITHUB_TOKEN"):
            headers["Authorization"] = "Bearer " + os.environ["GITHUB_TOKEN"]
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=30) as r:
            return r.read()
    except urllib.error.HTTPError as e:
        if e.code in (403, 429) and e.headers.get("X-RateLimit-Remaining") == "0":
            wait = int(e.headers.get("X-RateLimit-Reset", time.time())) - int(time.time())
            sys.exit(f"GitHub API limit reached, resets in {max(wait, 0) // 60 + 1} min. "
                     "Export GITHUB_TOKEN to raise it.")
        raise


def latest_release(repo):
    """The newest release that is neither a draft nor a prerelease."""
    try:
        d = json.loads(http(f"https://api.github.com/repos/{repo}/releases/latest", api=True))
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise
    return {
        "tag": d["tag_name"],
        "date": d["published_at"][:10],
        "url": f"https://github.com/{repo}/releases",  # every release since ours, not just the newest
        "assets": {k for k, f in ASSETS.items() if f in {a["name"] for a in d["assets"]}},
    }


def asset_url(repo, tag, key):
    return f"https://github.com/{repo}/releases/download/{tag}/{ASSETS[key]}"


def prefetch(url):
    r = subprocess.run(["nix", "store", "prefetch-file", "--json", "--hash-type", "sha256", url],
                       capture_output=True, text=True)
    if r.returncode:
        sys.exit(f"prefetch failed: {url}\n{r.stderr.strip()}")
    j = json.loads(r.stdout)
    return j["hash"], Path(j["storePath"])


def installed_obsidian():
    """Obsidian's version in the live home-manager generation, or None."""
    gen = Path.home() / ".local/state/nix/profiles/home-manager"
    r = subprocess.run(["nix-store", "-qR", str(gen)], capture_output=True, text=True)
    m = re.search(r"^/nix/store/[a-z0-9]{32}-obsidian-(\d+\.\d+\.\d+)$", r.stdout, re.M)
    return m.group(1) if m else None


def nix_settings_keys(nix_file, attr):
    """Top-level settings keys that plugins.nix pins for `attr` (literal attrsets only)."""
    src = nix_file.read_text()
    m = re.search(rf"\n  {re.escape(attr)} = \{{\n(.*?)\n  \}};\n", src, re.S)
    if not m or "    settings =" not in m.group(1):
        return []
    return re.findall(r'^      "([^"]+)" =', m.group(1).split("    settings =", 1)[1], re.M)


class Pins:
    def __init__(self, path):
        self.path = path
        self.nix = path.with_name("plugins.nix")
        self.data = json.loads(path.read_text())

    def save(self):
        tmp = self.path.with_suffix(".json.tmp")
        tmp.write_text(json.dumps(self.data, indent=2) + "\n")
        tmp.replace(self.path)

    def select(self, names):
        unknown = [n for n in names if n not in self.data]
        if unknown:
            sys.exit(f"not in {self.path.name}: {', '.join(unknown)}")
        return names or list(self.data)


def notes_for(entry, rel, manifest, app):
    notes = []
    if vtuple(rel["tag"])[:1] > vtuple(entry.get("version", "0"))[:1]:
        notes.append("MAJOR")
    have, new = set(entry["hashes"]), rel["assets"]
    if have:  # a plugin being added has nothing to compare with
        notes += [f"+{ASSETS[k]}" for k in sorted(new - have)] + [f"-{ASSETS[k]}" for k in sorted(have - new)]
    if manifest:
        if manifest.get("version") != rel["tag"].lstrip("v"):
            notes.append(f"manifest says {manifest.get('version')}")
        need = manifest.get("minAppVersion")
        if app and need and vtuple(need) > vtuple(app):
            notes.append(f"NEEDS Obsidian {need} (have {app})")
    return notes


def cmd_check(pins, args):
    app = installed_obsidian()
    print(f"Obsidian in the live generation: {app or 'unknown'}\n")
    outdated = 0
    for name in pins.select(args.names):
        e = pins.data[name]
        rel = latest_release(e["repo"])
        if rel is None:
            print(f"{name:24} {e['version']:>10}   no releases found")
            continue
        if rel["tag"] == e["version"]:
            print(f"{name:24} {e['version']:>10}   up to date")
            continue
        if "hold" in e and name not in args.names:
            print(f"{name:24} {e['version']:>10}   held ({e['hold']}); latest {rel['tag']}")
            continue
        manifest = json.loads(http(asset_url(e["repo"], rel["tag"], "manifest")))
        notes = notes_for(e, rel, manifest, app)
        outdated += 1
        print(f"{name:24} {e['version']:>10} → {rel['tag']:<10} {rel['date']}  {' '.join(notes)}")
        if "MAJOR" in notes:
            print(f"{'':24} release notes: {rel['url']}")
    print(f"\n{outdated} to update." + (" Run: update-plugins.py update" if outdated else ""))


def pin_release(pins, name, e, rel, app):
    """Prefetch a release's assets into entry `e`. Returns the warnings."""
    missing = [ASSETS[k] for k in REQUIRED if k not in rel["assets"]]
    if missing:
        return None, [f"release {rel['tag']} has no {', '.join(missing)}, skipped"]
    hashes, paths = {}, {}
    for key in ASSETS:
        if key in rel["assets"]:
            hashes[key], paths[key] = prefetch(asset_url(e["repo"], rel["tag"], key))
    manifest = json.loads(paths["manifest"].read_text())
    warnings = [n for n in notes_for(e, rel, manifest, app) if n != "MAJOR"]
    keys = nix_settings_keys(pins.nix, name)
    if keys and e.get("version"):
        old_main = prefetch(asset_url(e["repo"], e["version"], "main"))[1].read_text(errors="replace")
        new_main = paths["main"].read_text(errors="replace")
        gone = [k for k in keys if k in old_main and k not in new_main]
        if gone:
            warnings.append(f"plugins.nix sets {', '.join(gone)}, which {rel['tag']} no longer reads")
    return {"version": rel["tag"], "hashes": hashes, "manifest": manifest}, warnings


def cmd_update(pins, args):
    app = installed_obsidian()
    changed = []
    for name in pins.select(args.names):
        e = pins.data[name]
        if "hold" in e and name not in args.names:
            continue
        rel = latest_release(e["repo"])
        if rel is None or rel["tag"] == e["version"]:
            continue
        print(f"{name}: {e['version']} → {rel['tag']}")
        pinned, warnings = pin_release(pins, name, e, rel, app)
        for w in warnings:
            print(f"  ! {w}")
        if pinned is None:
            continue
        old = e["version"]
        e["version"], e["hashes"] = pinned["version"], pinned["hashes"]
        changed.append((name, old, rel))
        pins.save()  # after each plugin, so an interrupted run keeps what it did
    if not changed:
        print("Everything is up to date.")
        return
    print(f"\nUpdated {len(changed)} in {pins.path.name}.")
    majors = [(n, r) for n, o, r in changed if vtuple(r["tag"])[:1] > vtuple(o)[:1]]
    if majors:
        print("Read the notes for the major versions before switching:")
        for n, r in majors:
            print(f"  {n}: {r['url']}")
    print("Next: git diff, then build and switch (OBSIDIAN.md, 'Updating').")


def cmd_add(pins, args):
    repo = args.repo.strip("/")
    rel = latest_release(repo)
    if rel is None:
        sys.exit(f"{repo} has no releases")
    pinned, warnings = pin_release(pins, "", {"repo": repo, "hashes": {}}, rel, installed_obsidian())
    for w in warnings:
        print(f"  ! {w}")
    if pinned is None:
        sys.exit(1)
    pid = pinned["manifest"]["id"]
    attr = args.name or re.sub(r"[-_ ](\w)", lambda m: m.group(1).upper(),
                               re.sub(r"^obsidian-", "", pid))
    if attr in pins.data:
        sys.exit(f"{attr} is already in {pins.path.name}; pass --name")
    pins.data[attr] = {"repo": repo, "version": pinned["version"], "pname": pid,
                       "hashes": pinned["hashes"]}
    pins.save()
    print(f"Pinned {pid} {pinned['version']} as `{attr}`. Now add to plugins.nix:\n")
    print(f"  {attr} = {{\n    pkg = mkPlugin \"{attr}\";\n  }};\n")
    print(f"and `{attr}` to communityPlugins in default.nix. Then git add plugins.json if it is new.")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--file", type=Path, default=HERE / "plugins.json", help="pins file (default: next to this script)")
    sub = ap.add_subparsers(dest="cmd")
    for c in ("check", "update"):
        p = sub.add_parser(c)
        p.add_argument("names", nargs="*", help="attribute names in plugins.json (default: all; naming a held plugin includes it)")
    p = sub.add_parser("add")
    p.add_argument("repo", help="OWNER/REPO on GitHub")
    p.add_argument("--name", help="attribute name (default: from the plugin id)")
    args = ap.parse_args()
    if args.cmd is None:
        args.cmd, args.names = "check", []
    pins = Pins(args.file.resolve())
    {"check": cmd_check, "update": cmd_update, "add": cmd_add}[args.cmd](pins, args)


if __name__ == "__main__":
    main()
