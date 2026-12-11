#!/usr/bin/env bash
# Adjust the in-container kimi user to match the host user's UID/GID so files
# created in the mounted project are owned by the host user, not root.
set -euo pipefail

USER_UID=${USER_UID:-1000}
USER_GID=${USER_GID:-1000}

# Treat empty values as unset so a missing compose default does not break usermod.
[ -z "$USER_UID" ] && USER_UID=1000
[ -z "$USER_GID" ] && USER_GID=1000
USERNAME=kimi

if [ "$(id -u "$USERNAME")" != "$USER_UID" ]; then
  usermod -u "$USER_UID" "$USERNAME"
fi

if [ "$(id -g "$USERNAME")" != "$USER_GID" ]; then
  groupmod -g "$USER_GID" "$USERNAME"
fi

# Keep Kimi runtime data inside the mounted per-project home directory.
KIMI_CODE_HOME="${KIMI_CODE_HOME:-/home/kimi/.kimi-code}"
mkdir -p "$KIMI_CODE_HOME"
export KIMI_CODE_HOME

# Move sessions recorded under the legacy /workspace mount to
# /workspace/<PROJECT_NAME> before Kimi starts.  Runs as root; the chown
# below restores ownership to the kimi user.
if [ -n "${PROJECT_NAME:-}" ] && [ -x /usr/local/bin/migrate-workspace.sh ]; then
  /usr/local/bin/migrate-workspace.sh
fi

# Ensure the mounted home directory is writable by the user.  The mounted
# project directory is deliberately NOT chowned: it is the user's real
# project and its ownership must be left alone.
chown -R "$USER_UID:$USER_GID" /home/"$USERNAME" 2>/dev/null || true

# Drop privileges.  su-exec is available on Alpine, gosu on the Debian-based
# images we build; runuser (util-linux) is the last resort.
if command -v su-exec >/dev/null 2>&1; then
  exec su-exec "$USERNAME" "$@"
elif command -v gosu >/dev/null 2>&1; then
  exec gosu "$USERNAME" "$@"
else
  exec runuser -u "$USERNAME" -- "$@"
fi
