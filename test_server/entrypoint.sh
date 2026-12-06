#!/bin/bash
# Creates the test account, then runs smbd in the foreground.
set -euo pipefail

SMB_USER="${SMB_USER:-smbuser}"
SMB_PASSWORD="${SMB_PASSWORD:-smbpassword}"

if ! id "$SMB_USER" >/dev/null 2>&1; then
  useradd --no-create-home --shell /usr/sbin/nologin "$SMB_USER"
fi

# `smbpasswd -s` reads the password twice from stdin.
printf '%s\n%s\n' "$SMB_PASSWORD" "$SMB_PASSWORD" \
  | smbpasswd -s -a "$SMB_USER"
smbpasswd -e "$SMB_USER" >/dev/null

# Make sure every share directory exists and is writable by the test user.
for share in public private signed encrypted; do
  dir="/samba/data/$share"
  mkdir -p "$dir"
done
chown -R "$SMB_USER" /samba/data/private /samba/data/signed \
  /samba/data/encrypted 2>/dev/null || true
chmod -R a+rwX /samba/data/public 2>/dev/null || true

testparm -s >/dev/null
echo "smbd starting: $(smbd --version)"
exec smbd --foreground --no-process-group --debug-stdout
