#!/usr/bin/env bash
# Usage: colima-reset.sh [--oracle]   (deletes the VM of the profile and starts it fresh)
set -euo pipefail

PROFILE=default
[[ "${1:-}" == "--oracle" ]] && PROFILE=oracle

colima stop --profile "$PROFILE" --force 2>/dev/null || true
colima delete --profile "$PROFILE" --force

exec "$(dirname "$0")/colima-start.sh" "$@"
