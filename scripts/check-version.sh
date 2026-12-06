#!/bin/bash
# Fail if the installed Stashbase CLI is newer than the version syntax.md was synced with.
set -euo pipefail
cd "$(dirname "$0")/.."
stamp=$(grep -o 'Synced with CLI [0-9.]*[0-9]' skills/stashbase-profiles/references/syntax.md | grep -o '[0-9.]*$')
installed=$(stashbase --version | grep -o '[0-9][0-9.]*' | head -1)
echo "syntax.md synced with $stamp; installed CLI $installed"
if [ "$stamp" != "$installed" ] && [ "$(printf '%s\n%s\n' "$stamp" "$installed" | sort -V | tail -1)" = "$installed" ]; then
  echo "CLI is newer: re-check references/syntax.md against the docs, then update the stamp." >&2; exit 1
fi
