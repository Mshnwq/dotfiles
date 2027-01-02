# Body of `vault-skills` (vault.nix sets $vault and ${skills[@]}): copy the shared
# skills into the vault, then show what changed. Never commits or pushes.
force=
case "${1:-}" in
"") ;;
--force) force=1 ;;
*)
  echo "usage: vault-skills [--force]   (--force: overwrite uncommitted edits in the vault)" >&2; exit 2
  ;;
esac

git -C "$vault" rev-parse --git-dir >/dev/null || {
  echo "vault-skills: $vault is not a git repository" >&2; exit 1
}
mkdir -p "$vault/skills"
status=0
for name in "${!skills[@]}"; do
  src=${skills[$name]} dst=$vault/skills/$name
  if [[ -e $dst ]] && diff -rq "$src" "$dst" >/dev/null; then
    echo "$name: up to date"
  elif [[ -z $force && -e $dst && -n $(git -C "$vault" status --porcelain -- "skills/$name") ]]; then
    echo "$name: SKIPPED, the vault has uncommitted edits (commit them, or use --force)" >&2
    status=1
  else
    rsync -r --links --perms --checksum --delete --chmod=u+w "$src/" "$dst/"
    echo "$name: copied"
  fi
done
for dir in "$vault"/skills/*/; do
  [[ -d $dir ]] || continue
  name=$(basename "$dir")
  [[ -v "skills[$name]" ]] || echo "$name: only in the vault, not in the dotfiles (a proposal, or no longer shared)"
done
git -C "$vault" status --short -- skills
exit "$status"
