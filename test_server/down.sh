#!/bin/bash
# Stops the test matrix. Pass --purge to delete the seeded dataset too.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$here"
# shellcheck source=test_server/runtime.sh
source "$here/runtime.sh"
samba_go_find_engine || true
if compose_cmd="$(samba_go_find_compose)"; then
  $compose_cmd down -v
fi
if [[ "${1:-}" == "--purge" ]]; then
  echo "removing $here/data"
  rm -rf "$here/data"
fi
