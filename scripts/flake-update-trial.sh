#!/usr/bin/env bash
# Trial: does `flake-gate update` reach what flake-update.sh --ci just did,
# starting from the same commit? It only reports. Delete this with
# flake-update.sh once the Go updater takes over.
#
# agree         same outcome, reasons, lock, flake.nix and step outputs
# DISAGREE      a difference the two updaters are responsible for
# inconclusive  the world changed between the runs, or neither finished
#
# Usage: flake-update-trial.sh [inputs...]   (the ones flake-update.sh got)
# $BASH_CHANGED and $BASH_HELD carry the step outputs flake-update.sh set.
set -euo pipefail
export LC_ALL=C # sort, join and comm must agree
cd "$(dirname "${BASH_SOURCE[0]}")/.."
: "${RUNNER_TEMP:?flake-update.sh --ci left its results there}"

work="$(mktemp -d "$RUNNER_TEMP/updater-trial.XXXXXX")"
trap 'git worktree remove --force "$work/repo" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
mkdir "$work/bash" "$work/go"
# HEAD is still the starting commit: the new lock is only in the work tree.
git worktree add --quiet --detach "$work/repo" HEAD
cp "$work/repo/flake.lock" "$work/start.lock"

# Bounded here, below the step's own limit: a runner that times a step out only
# kills the outer shell, and the rest would keep running beside the real build.
gate="$(timeout --kill-after=30s 10m nix build "$work/repo#flake-gate" --accept-flake-config --no-link --print-out-paths)" || gate=""
rc=0
if [ -n "$gate" ]; then
  # The trial's own ::error lines must not annotate the run.
  token="trial-$RANDOM$RANDOM"
  echo "::stop-commands::$token"
  GITHUB_OUTPUT="$work/go/outputs" timeout --kill-after=30s 40m \
    "$gate/bin/flake-gate" update --ci --repo "$work/repo" --out "$work/go" -- "$@" 2>&1 | tee "$work/go/log" || rc=$?
  echo
  echo "::$token::"
fi

# outcome <dir with the result files> <what it is without any>
outcome() {
  if [ -f "$1/commit-message.txt" ]; then
    echo "done"
  elif grep -qs '^## flake-update: cannot judge' "$1/flake-update-summary.md"; then
    echo "cannot judge: $(sed -n 3p "$1/flake-update-summary.md")"
  else
    echo "$2"
  fi
}
bash_did="$(outcome "$RUNNER_TEMP" failed)"
go_did="$(outcome "$work/go" "failed (exit $rc)")"
# After the switch the exit code is what the workflow sees, not the files.
case "$go_did/$rc" in
  done/0) [ -s "$work/go/flake-update-summary.md" ] || go_did="failed (no job summary)" ;;
  "cannot judge"*/2 | failed*) ;;
  *) go_did="failed (exit $rc) after reporting: $go_did" ;;
esac
if [ "$rc" -ne 0 ] && [ -n "$(git -C "$work/repo" status --porcelain)" ]; then
  go_did="failed (changed the repository on exit $rc)"
fi

# pins <flake.lock>: "input rev12" for every root input
pins() {
  jq -r '.nodes as $n | .nodes.root.inputs | to_entries[] | select(.value | type == "string")
    | "\(.key) \(($n[.value].locked | .rev // .narHash // "?")[0:12])"' "$1" | sort
}

# compare_locks prints what differs, or nothing. Sets $moved to the inputs whose
# tip changed between the runs: pinned differently, and bumped on purpose by the
# Go run, which came second.
moved=""
compare_locks() {
  local side
  if ! jq -e .nodes "$work/repo/flake.lock" >/dev/null 2>&1; then
    echo "flake-gate update left an unreadable flake.lock"
    return
  fi
  pins "$work/start.lock" >"$work/start.pins"
  pins flake.lock >"$work/bash/pins"
  pins "$work/repo/flake.lock" >"$work/go/pins"
  cp "$RUNNER_TEMP/commit-message.txt" "$work/bash/commit-message.txt"
  moved="$(join "$work/bash/pins" "$work/go/pins" | join - "$work/start.pins" | awk '$2 != $3 && $3 != $4 { print $1 }' \
    | comm -12 - <(sed -n 's/^kept: \(.*\) -> .*$/\1/p' "$work/go/commit-message.txt" | sort) \
    | comm -12 - <(if [ "$#" -gt 0 ]; then printf '%s\n' "$@"; else cut -d' ' -f1 "$work/start.pins"; fi | sort -u) \
    | paste -sd ' ' -)"
  for side in bash go; do
    # Each report must name what that side really locked.
    sed -n 's/^kept: \(.*\) -> \(.*\)$/\1 \2/p' "$work/$side/commit-message.txt" | sort | comm -23 - "$work/$side/pins" \
      | sed "s/^/$side reports a rev it did not lock: /"
    # What a moved tip explains is set aside; the rest has to match.
    awk -v moved="$moved" 'BEGIN { split(moved, m, " "); for (i in m) skip[m[i]] = 1 } !($1 == "kept:" && $2 in skip)' \
      "$work/$side/commit-message.txt" >"$work/$side/message"
  done
  # -N: a missing file is a difference, not an error to skip.
  diff -uN --label flake-update.sh --label "flake-gate update" "$work/bash/message" "$work/go/message" || true
  if [ -z "$moved" ]; then
    diff -uN --label "flake-update.sh flake.lock" --label "flake-gate update flake.lock" flake.lock "$work/repo/flake.lock" || true
    diff -uN --label "flake-update.sh flake.nix" --label "flake-gate update flake.nix" flake.nix "$work/repo/flake.nix" || true
    diff -u --label "flake-update.sh git status" --label "flake-gate update git status" \
      <(git status --porcelain) <(git -C "$work/repo" status --porcelain) || true
    if [ -n "${BASH_CHANGED:-}${BASH_HELD:-}" ]; then
      printf 'changed=%s\nheld=%s\n' "${BASH_CHANGED:-}" "${BASH_HELD:-}" \
        | diff -uN --label "flake-update.sh outputs" --label "flake-gate update outputs" - "$work/go/outputs" || true
    fi
  fi
}

both="flake-update.sh: $bash_did; flake-gate update: $go_did"
case "$bash_did/$go_did" in
  done/done)
    compare_locks "$@" >"$work/differences"
    detail="kept $(grep -c '^kept: ' "$RUNNER_TEMP/commit-message.txt" || true), held $(grep -c '^held: ' "$RUNNER_TEMP/commit-message.txt" || true)"
    if [ -s "$work/differences" ]; then
      verdict="DISAGREE"
      cat "$work/differences"
    elif [ -n "$moved" ]; then
      verdict="inconclusive"
      detail="$detail; same otherwise, but tips moved between the runs: $moved"
    else
      verdict="agree"
    fi
    ;;
  "cannot judge"*/"cannot judge"*)
    verdict="agree"
    detail="$bash_did"
    [ "$bash_did" = "$go_did" ] || { verdict="inconclusive"; detail="$both"; }
    ;;
  # An outage may hit only one of them, and flake-update.sh only fails when it
  # could verify nothing at all.
  "cannot judge"*/done | done/"cannot judge"* | failed/*) verdict="inconclusive"; detail="$both" ;;
  *)
    verdict="DISAGREE"
    detail="$both"
    if [ -z "$gate" ] || grep -qs 'batch bump failed to resolve' "$work/go/log"; then verdict="inconclusive"; fi
    ;;
esac
[ -n "$gate" ] || detail="$detail (the gate did not build)"

echo ">> updater trial: $verdict - $detail"
if [ "$verdict" = "DISAGREE" ]; then
  echo "::warning title=updater trial::flake-gate update disagrees with flake-update.sh - $detail"
elif [ "$verdict" = "inconclusive" ]; then
  # Visible, so a bug that only ever ends up here does not go unnoticed.
  echo "::notice title=updater trial::inconclusive - $detail"
fi
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  printf '### Updater trial\n\n`flake-gate update` vs `flake-update.sh`: **%s** - %s\n\n' "$verdict" "$detail" >>"$GITHUB_STEP_SUMMARY"
fi
