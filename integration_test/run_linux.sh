#!/bin/bash
# Runs an integration_test file against the real Linux app, with the app's
# data (database, preferences, documents, caches) in a throwaway directory so
# nothing touches the developer's own SambaGo data.
#
#   integration_test/run_linux.sh integration_test/servers_test.dart [--no-keyring]
#
# The Samba matrix must be up (./test_server/up.sh); the tests FAIL if it is
# not. --no-keyring hides the D-Bus session so the app sees no Secret Service
# (SRV-06). The OS keyring is otherwise the real one: tests that save a
# password delete it again.
set -euo pipefail
export PATH="/opt/flutter/bin:$PATH"
cd "$(dirname "${BASH_SOURCE[0]}")/.."
file="$1"; shift || true
box="$(mktemp -d /tmp/samba_go_qa.XXXXXX)"
mkdir -p "$box/data" "$box/config" "$box/cache" "$box/docs"
cat > "$box/config/user-dirs.dirs" <<DIRS
XDG_DOCUMENTS_DIR="$box/docs"
XDG_DOWNLOAD_DIR="$box/docs"
DIRS
export QA_SANDBOX="$box"
export XDG_DATA_HOME="$box/data" XDG_CACHE_HOME="$box/cache"
export XDG_CONFIG_HOME="$box/config"
if [[ "${1:-}" == "--no-keyring" ]]; then
  export DBUS_SESSION_BUS_ADDRESS="unix:path=/nonexistent"
fi
echo "sandbox: $box"
flutter test "$file" -d linux -r expanded
