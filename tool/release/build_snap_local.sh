#!/usr/bin/env bash
# The supported production entry point. Never installs or uploads a package.
set -euo pipefail
exec /usr/bin/python3 -I "$(dirname "$(readlink -f "$0")")/build_snap_local.py" "$@"
