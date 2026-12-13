#!/usr/bin/env bash
TEST_DIR="$(CDPATH='' cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 1
exec python3 -I -B "$TEST_DIR/review_delivery_cases.py" "$TEST_DIR/.." "$BASH"
