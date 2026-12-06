#!/bin/bash
# Stops the test matrix. Pass --purge to delete the seeded dataset too.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$here"
if docker compose version >/dev/null 2>&1; then
  docker compose down -v
elif command -v podman-compose >/dev/null 2>&1; then
  podman-compose down -v
fi
if [[ "${1:-}" == "--purge" ]]; then
  echo "removing $here/data"
  rm -rf "$here/data"
fi
