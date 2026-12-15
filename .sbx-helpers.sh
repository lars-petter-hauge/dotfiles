SBX_DEV_IMAGE="ghcr.io/lars-petter-hauge/dotfiles-sbx:latest"

function _sbx_dev_help() {
  cat <<'EOF'
Usage: dev [options] [project] [rm]

Enter, list, or remove a Docker Sandbox.

Arguments:
  project             Local Git checkout to clone into the sandbox
  rm                  Remove the sandbox

Options:
  -h, --help          Show this help
  -n, --name NAME     Override the sandbox name

Examples:
  dev
  dev .
  dev myproj
  dev --name myproj-feature myproj
  dev myproj rm
EOF
}

# Convert a project name to an sbx-safe name.
# Examples: "My Project!!" -> "my-project", "a" -> "a-dev".
function _sbx_dev_slug() {
  local name
  name="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9.-]/-/g; s/--*/-/g; s/^[^a-z0-9]*//; s/[^a-z0-9]*$//')"
  [[ ${#name} -ge 2 ]] || name="${name}-dev"
  printf '%s\n' "$name"
}

function _sbx_dev_valid_name() {
  [[ "$1" != "default" ]] && printf '%s' "$1" | grep -Eq '^[[:alnum:]][[:alnum:].-]+$'
}

function _sbx_dev_sandbox_exists() {
  local name="$1"
  local sandboxes
  sandboxes="$(sbx ls -q)" || return 2
  printf '%s\n' "$sandboxes" | grep -Fxq -- "$name"
}

function _sbx_dev_set_github_secret() {
  local token_file="$HOME/.config/gh-copilot-token"
  if [[ ! -s "$token_file" ]]; then
    echo "dev: GitHub Copilot token not found: $token_file" >&2
    return 1
  fi

  sbx secret set github \
    --sandbox "$1" \
    --command 'cat "$HOME/.config/gh-copilot-token"' \
    --refresh on-demand >/dev/null
}

function dev() {
  local name=""

  while (( $# > 0 )); do
    case "$1" in
      -h|--help)
        _sbx_dev_help
        return 0
        ;;
      -n|--name)
        if (( $# < 2 )); then
          echo "dev: $1 requires a name" >&2
          return 1
        fi
        name="$2"
        shift 2
        ;;
      --name=*)
        name="${1#*=}"
        shift
        ;;
      --)
        shift
        break
        ;;
      -*)
        echo "dev: unknown option: $1" >&2
        return 1
        ;;
      *)
        break
        ;;
    esac
  done

  if (( $# == 0 )) && [[ -z "$name" ]]; then
    sbx ls
    return $?
  fi

  if (( $# < 1 || $# > 2 )); then
    echo "dev: expected a project and optional rm action" >&2
    return 1
  fi

  local action="${2:-enter}"
  if [[ "$action" != "enter" && "$action" != "rm" ]]; then
    echo "dev: unknown action: $action" >&2
    return 1
  fi

  local project_path
  project_path="$(cd "$1" && pwd -P)" || return 1

  local workspace
  workspace="$(git -C "$project_path" rev-parse --show-toplevel 2>/dev/null)" || {
    echo "dev: $project_path must be a Git repository" >&2
    return 1
  }
  workspace="$(cd "$workspace" && pwd -P)" || return 1

  if [[ -z "$name" ]]; then
    name="$(_sbx_dev_slug "$(basename "$workspace")")"
  elif ! _sbx_dev_valid_name "$name"; then
    echo "dev: invalid sandbox name: $name" >&2
    return 1
  fi

  _sbx_dev_sandbox_exists "$name"
  local sandbox_status=$?
  if (( sandbox_status > 1 )); then
    return 1
  fi

  if [[ "$action" == "rm" ]]; then
    if (( sandbox_status == 0 )); then
      sbx stop "$name" >/dev/null 2>&1
      sbx rm "$name" || return 1
    fi

    sbx secret rm github --sandbox "$name" --force >/dev/null 2>&1

    return 0
  fi

  _sbx_dev_set_github_secret "$name" || return 1

  if (( sandbox_status == 1 )); then
    sbx create \
      --clone \
      --name "$name" \
      --pull always \
      --template "$SBX_DEV_IMAGE" \
      copilot \
      "$workspace" || return 1
  fi

  # Docker Sandboxes exposes its managed GitHub secret as a gho_-prefixed
  # sentinel, which makes Copilot CLI select an incompatible OAuth flow
  # (https://github.com/docker/sbx-releases/issues/231). Forward the real
  # fine-grained PAT with "Copilot Requests" permission under Copilot's
  # preferred variable instead. This exposes the PAT to sandbox processes.
  export COPILOT_GITHUB_TOKEN="$(cat "$HOME/.config/gh-copilot-token")"
  sbx exec "$name" git -C "$workspace" remote add host /run/sandbox/source 2>/dev/null
  sbx exec -it -e COPILOT_GITHUB_TOKEN -e SHELL=/bin/zsh "$name" zellij attach --create main
  exec "${SHELL:-/bin/zsh}" -l
}
