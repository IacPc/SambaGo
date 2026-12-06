#!/bin/bash
# Brings the test matrix up and seeds the section 10.3 dataset.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$here"

compose() {
  if docker compose version >/dev/null 2>&1; then
    docker compose "$@"
  elif command -v podman-compose >/dev/null 2>&1; then
    podman-compose "$@"
  else
    echo "Neither 'docker compose' nor 'podman-compose' is available." >&2
    exit 1
  fi
}

if ! docker info >/dev/null 2>&1; then
  cat >&2 <<'MSG'
The Docker daemon is not reachable.

Start it with:
    sudo systemctl start docker

The integration tests skip themselves when the server is absent, so this is
only needed to run them.
MSG
  exit 1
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
