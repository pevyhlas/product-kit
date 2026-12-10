#!/usr/bin/env bash
# Local compatibility probe for a candidate under review. Not a sandbox.
set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
exec python3 -I "$SCRIPT_DIR/source_probe.py" "$@"
