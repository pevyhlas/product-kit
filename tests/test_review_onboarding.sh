#!/usr/bin/env bash
# Offline settings fixtures plus installed entry point and pinned-source proof.
TEST_DIR="$(CDPATH='' cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 1
exec python3 -I -B "$TEST_DIR/review_onboarding_cases.py" "$TEST_DIR/.." "$BASH"
