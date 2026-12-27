# shellcheck shell=bash
usage() {
  cat <<'HELP'
local-llm           open opencode on the local model in this folder
local-llm run ...   pass a task to opencode, e.g. run "explain this repo"
local-llm web       open the chat page
strata launch       choose, download or switch models
strata launch --stop
                    unload the model and free the GPU
HELP
}

die() {
  echo "$*" >&2
  exit 1
}

# Strata may print a notice after the JSON, so read only the first value.
strata_json() {
  local out
  out=$(strata "${@:2}" --output json)
  jq -nre "first(inputs) | $1" <<<"$out"
}

serving_url() {
  strata_json '[.running[] | select(.state == "ready")][0].url' launch --status
}

# The last used preset, unless a model is already loaded.
ensure_serving() {
  local preset
  serving_url >/dev/null && return
  preset=$(strata_json '.presets[0].name // empty' launch --list-presets || true)
  [ -n "$preset" ] || die "Choose a model first: strata launch"
  strata launch --no-tui --yes --preset "$preset"
}

# Strata writes the settings for the loaded model; we add the local-only lock.
# Thinking counts as output, and Strata's cap of an eighth cuts off file writes.
opencode_config() {
  strata_json '
    .files[0].text | fromjson
    | .enabled_providers = ["strata"]
    | del(.compaction)
    | .providers.strata.models[].limit |= (
        .output = ([.output, (.context * 3 / 10 | floor)] | max)
        | .input = .context - .output
      )
    | tojson' connect opencode
}

# Sees the Nix store, its own home and this project; nothing else of $HOME.
# The Nix daemon is hidden: this user is trusted there, which is close to root.
opencode() {
  local project settings sandbox_home=${XDG_DATA_HOME:-$HOME/.local/share}/local-llm
  project=$(pwd -P)
  if [ "$project" = / ] || [[ "$HOME/" == "$project/"* ]]; then
    die "Run this in a project folder: opencode can read and change everything in the folder it starts in."
  fi
  ensure_serving
  settings=$(opencode_config)
  mkdir -p "$sandbox_home"
  # --standalone: the background service has one fixed port, so a second project would fail.
  exec bwrap --unshare-pid --die-with-parent --clearenv \
    --ro-bind /nix /nix --tmpfs /nix/var/nix/daemon-socket \
    --ro-bind /etc /etc --ro-bind /bin /bin --ro-bind /usr /usr \
    --ro-bind /run/current-system /run/current-system --ro-bind-try /run/systemd/resolve /run/systemd/resolve \
    --proc /proc --dev /dev --tmpfs /tmp \
    --bind "$sandbox_home" "$HOME" --bind "$project" "$project" --chdir "$project" \
    --setenv HOME "$HOME" --setenv PATH "$PATH" --setenv TERM "${TERM:-xterm-256color}" \
    --setenv COLORTERM "${COLORTERM:-}" --setenv LANG "${LANG:-C.UTF-8}" \
    --setenv OPENCODE_CONFIG_CONTENT "$settings" \
    --setenv OPENCODE_DISABLE_PROJECT_CONFIG 1 --setenv OPENCODE_DISABLE_FREE_MODELS 1 \
    --setenv OPENCODE_DISABLE_MODELS_FETCH 1 --setenv OPENCODE_DISABLE_AUTOUPDATE 1 \
    "$OPENCODE" "$@"
}

case "${1:-}" in
"") opencode --standalone --auto ;;
run)
  shift
  opencode run --standalone --auto "$@"
  ;;
web)
  ensure_serving
  xdg-open "$(serving_url)"
  ;;
help | -h | --help) usage ;;
*)
  usage >&2
  exit 1
  ;;
esac
