#!/bin/bash
# Brings the test matrix up and seeds the section 10.3 dataset.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$here"

# shellcheck source=test_server/runtime.sh
source "$here/runtime.sh"

if ! compose_cmd="$(samba_go_find_compose)"; then
  echo "Neither 'docker compose' nor 'podman-compose' is available." >&2
  exit 1
fi
compose() { $compose_cmd "$@"; }

if ! samba_go_find_engine; then
  cat >&2 <<'MSG'
No container engine answered.

Start one with either of:
    systemctl --user start podman.socket     # rootless, no sudo
    sudo systemctl start docker

The integration tests skip themselves when the server is absent, so this is
only needed to run them.
MSG
  exit 1
fi
echo "==> engine: ${DOCKER_HOST:-the default docker socket}"

# Stopped before the dataset is touched, and started again after. Both of the
# steps below change who owns files under ./data, and a container that is
# already serving them would keep the permissions it started with -- so a
# second ./up.sh would leave a matrix whose write tests fail. Stopping first
# also makes the script idempotent rather than order-dependent.
echo "==> stopping anything already running"
compose down >/dev/null 2>&1 || true

# A rootless engine maps the container's users into this account's subuid
# range, so files the Samba containers created are owned by a uid this user
# cannot write to directly -- and re-seeding fails with EACCES on its second
# run. Inside the user namespace this account *is* uid 0, so `chown 0:0` there
# is what hands the tree back -- `chown $(id -u)` would aim at a subuid and
# leave it just as unreadable. Harmless when the tree is already ours, and
# skipped when the engine is a rootful Docker, where the question does not
# arise.
if [[ -d "$here/data" ]] && [[ -n "${DOCKER_HOST:-}" ]] \
  && command -v podman >/dev/null 2>&1; then
  echo "==> reclaiming $here/data from the container's user namespace"
  podman unshare chown -R 0:0 "$here/data" || true
  podman unshare chmod -R u+rwX "$here/data" || true
fi

echo "==> seeding the dataset (section 10.3)"
python3 -I "$here/seed_dataset.py" --root "$here/data"

echo "==> building and starting the servers"
compose up -d --build

echo "==> waiting for port 1445"
for _ in $(seq 1 60); do
  if (exec 3<>/dev/tcp/127.0.0.1/1445) 2>/dev/null; then
    echo "    up"
    break
  fi
  sleep 1
done

cat <<'MSG'

Test matrix ready:
  //127.0.0.1:1445/public      guest, no password
  //127.0.0.1:1445/private     smbuser / smbpassword
  //127.0.0.1:1445/encrypted   smbuser / smbpassword, SMB3 seal required
  //127.0.0.1:1446/signed      smbuser / smbpassword, signing mandatory

From the Android emulator use 10.0.2.2 instead of 127.0.0.1.
Run the M0 spike with:  dart run tool/m0_spike.dart
MSG
