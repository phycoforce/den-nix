#!/usr/bin/env bash
# lock-diff: which ROOT inputs moved between two locks, keyed on the root
# alias - never the node name: the node called "nixpkgs" is nix-cachyos-
# kernel's own pin, not the system's. Transitive nodes are prefixed "~".
set -euo pipefail

old="${1:-}"
new="${2:-flake.lock}"

revs() {
  jq -r '
    (.nodes.root.inputs | to_entries | map({key: .value, value: .key}) | from_entries) as $alias
    | .nodes | to_entries[] | select(.value.locked)
    | "\($alias[.key] // ("~" + .key)) \(.value.locked.rev // .value.locked.narHash)"
  ' "$1" | sort
}

scratch=""
trap '[ -z "$scratch" ] || rm -f "$scratch"' EXIT
if [ -z "$old" ]; then
  scratch="$(mktemp "${TMPDIR:-/tmp}/flake.lock.head.XXXXXX")"
  git show HEAD:flake.lock >"$scratch"
  old="$scratch"
fi
# Captured first: a jq failure inside <(...) is invisible to set -e.
old_revs="$(revs "$old")"
new_revs="$(revs "$new")"
diff -u <(printf '%s\n' "$old_revs") <(printf '%s\n' "$new_revs") || [ "$?" -eq 1 ]
