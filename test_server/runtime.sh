# Finds a container runtime and exports DOCKER_HOST so `docker compose` talks
# to it. Sourced by up.sh and down.sh; not meant to be run on its own.
#
# A rootless Podman is as good as Docker here and needs no sudo, which is why
# this looks for one rather than telling the user to start a daemon they may
# have deliberately not installed. Podman's socket is often present but not
# listening, so this starts the user unit when it has to.

# Prints the compose command to use, or returns 1.
samba_go_find_compose() {
  if docker compose version >/dev/null 2>&1; then
    echo "docker compose"
  elif command -v podman-compose >/dev/null 2>&1; then
    echo "podman-compose"
  else
    return 1
  fi
}

# Exports DOCKER_HOST when the engine reachable is Podman's. Returns 1 when
# no engine answers at all.
samba_go_find_engine() {
  # Already pointed somewhere that answers: leave it alone.
  if [[ -n "${DOCKER_HOST:-}" ]] && docker ps >/dev/null 2>&1; then
    return 0
  fi
  unset DOCKER_HOST
  if docker ps >/dev/null 2>&1; then
    return 0
  fi

  local socket="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/podman/podman.sock"
  if [[ ! -S "$socket" ]] && command -v systemctl >/dev/null 2>&1; then
    systemctl --user start podman.socket >/dev/null 2>&1 || true
    # The unit activates lazily, so the socket can take a moment to appear.
    for _ in 1 2 3 4 5; do
      [[ -S "$socket" ]] && break
      sleep 1
    done
  fi
  if [[ -S "$socket" ]]; then
    export DOCKER_HOST="unix://$socket"
    docker ps >/dev/null 2>&1 && return 0
  fi
  return 1
}
