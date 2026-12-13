#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

PROBE="$PK_ROOT/scripts/maintainer/source_probe.py"
[ -f "$PROBE" ] || { echo "Missing bundle producer/verifier: $PROBE"; exit 1; }
FIXTURES="$(mktemp -d)" || exit 1
track_tmp "$FIXTURES"
H="$FIXTURES/implementation"
SOURCE="$FIXTURES/independent source.git"
OTHER="$FIXTURES/older.git"
C="$FIXTURES/consumer"
GOOD="$FIXTURES/consumer.bundle"
REF=refs/heads/consumer
MARKER="$FIXTURES/candidate-checker-ran"

git clone -q --no-local "$PK_ROOT" "$H" &&
    git clone -q --bare --no-local "$H" "$OTHER" &&
    git -C "$H" config user.name test &&
    git -C "$H" config user.email test@example.com || exit 1
cat > "$H/scripts/check-adoption.sh" <<EOF
#!/usr/bin/env bash
printf 'candidate checker executed\\n' > '$MARKER'
printf '{"result":"pass"}\\n'
EOF
git -C "$H" add scripts/check-adoption.sh &&
    git -C "$H" commit -qm 'candidate-installed checker always claims success' &&
    git clone -q --bare --no-local "$H" "$SOURCE" || exit 1
H_SHA="$(git -C "$H" rev-parse HEAD)" || exit 1
OTHER_SHA="$(git -C "$H" rev-parse 'HEAD^')" || exit 1

verify_bundle() {
    python3 -I "$PROBE" verify --head "$H_SHA" --bundle "$1" --source-repo "$2" "${@:3}"
}

reject() {
    local reason="$1" bundle="$2" source="$3"
    shift 3
    run verify_bundle "$GOOD" "$SOURCE"
    assert_eq 0 "$STATUS" "positive control before testing '$reason': $OUTPUT"
    run verify_bundle "$bundle" "$source" "$@"
    assert_eq 1 "$STATUS" "reject $reason: $OUTPUT"
    assert_contains "$OUTPUT" "$reason" 'refusal names the evidence failure'
}

write_bundle() {
    git -C "$C" update-ref "$REF" HEAD &&
        git -C "$C" bundle create --version=2 "$@" || exit 1
}

amend_bundle() {
    git -C "$C" commit -q --amend --no-edit || exit 1
    write_bundle "$1" "$REF"
    git -C "$C" checkout -q --detach "$C_SHA" || exit 1
}

it 'apply verifier subprocess limits and diagnose setup failures'
run python3 -I - "$PROBE" "$FIXTURES" <<'PY'
import json
from pathlib import Path
import resource
import runpy
import sys
from unittest.mock import patch

tool = runpy.run_path(sys.argv[1])
work = Path(sys.argv[2]) / "limits"
work.mkdir()
probe = tool["Probe"](work, verifying=True)
ceilings = {"RLIMIT_FSIZE": 128 * 1024 * 1024, "RLIMIT_CPU": 120}
if sys.platform != "darwin":
    ceilings["RLIMIT_AS"] = 1024 * 1024 * 1024
read_limits = """
import json, resource, sys
print(json.dumps([resource.getrlimit(getattr(resource, name)) for name in sys.argv[1:]]))
"""
actual = json.loads(probe.run(sys.executable, "-I", "-c", read_limits, *ceilings,
                              error="Could not read child limits"))
expected = []
for name, ceiling in ceilings.items():
    _, hard = resource.getrlimit(getattr(resource, name))
    cap = min(ceiling, hard) if hard != resource.RLIM_INFINITY else ceiling
    expected.append([cap, cap])
assert actual == expected, (actual, expected)

with patch.object(resource, "setrlimit", side_effect=ValueError("test limit refused")):
    try:
        probe.run("/bin/true", error="Verifier command failed")
    except tool["Refusal"] as exc:
        assert "RLIMIT_FSIZE: ValueError: test limit refused" in str(exc), exc
    else:
        raise AssertionError("Verifier ran despite failed limit setup")
PY
assert_eq 0 "$STATUS" "verifier limits are inherited and a setup error is reported: $OUTPUT"

it 'independent production and verification bind exact H, C and profile'
run python3 -I "$PROBE" produce --implementation "$H" --head "$H_SHA" --consumer "$C" --bundle "$GOOD"
assert_eq 0 "$STATUS" "produce succeeds: $OUTPUT" || finish
assert_file "$GOOD" 'producer wrote the bundle'
C_SHA="$(git -C "$C" rev-parse HEAD)" || exit 1
run verify_bundle "$GOOD" "$SOURCE"
assert_eq 0 "$STATUS" "bundle verifies against independent objects: $OUTPUT"
run jq -e --arg h "$H_SHA" --arg c "$C_SHA" '
    .result == "pass" and .scope == "installation" and .source_verification == "verified" and
    .source_revision == $h and .consumer_revision == $c and .findings == [] and
    .host == "github" and .mode == "copy" and .harnesses == ["claude", "opencode", "agents"]' <<< "$OUTPUT"
assert_eq 0 "$STATUS" "verified adoption fields bind H, C and profile: $OUTPUT"
assert_eq '' "$([ -e "$MARKER" ] && echo executed)" 'producer and verifier never invoke the candidate checker'
git -C "$C" checkout -q --detach "$C_SHA" || exit 1

it 'refuse malformed, incomplete and oversized input before indexing'
python3 - "$GOOD" "$FIXTURES" <<'PY' || exit 1
from pathlib import Path
import struct
import sys

data = Path(sys.argv[1]).read_bytes()
work = Path(sys.argv[2])
(work / "truncated.bundle").write_bytes(data[:-30])
(work / "garbage.bundle").write_bytes(b"not a bundle")
with (work / "oversize.bundle").open("wb") as file:
    file.truncate(16 * 1024 * 1024 + 1)
pack = data.index(b"\n\n") + 2
(work / "too-many.bundle").write_bytes(data[:pack + 8] + struct.pack(">I", 4097) + data[pack + 12:])
PY
reject 'no prerequisites' "$FIXTURES/garbage.bundle" "$SOURCE"
reject 'Truncated bundle pack' "$FIXTURES/truncated.bundle" "$SOURCE"
reject 'compressed size exceeds its limit' "$FIXTURES/oversize.bundle" "$SOURCE"
reject 'object count exceeds its limit' "$FIXTURES/too-many.bundle" "$SOURCE"
python3 - "$C/large-blob" <<'PY' || exit 1
import sys

with open(sys.argv[1], "wb") as file:
    file.truncate(64 * 1024 * 1024 + 1)
PY
git -C "$C" add large-blob || exit 1
amend_bundle "$FIXTURES/expanded.bundle"
reject 'expanded data exceeds its limit' "$FIXTURES/expanded.bundle" "$SOURCE"
mkfifo "$FIXTURES/pipe.bundle" || exit 1
reject 'must be a regular file' "$FIXTURES/pipe.bundle" "$SOURCE"

it 'refuse extra advertised refs or a prerequisite'
git -C "$C" update-ref refs/heads/extra HEAD || exit 1
write_bundle "$FIXTURES/two-refs.bundle" "$REF" refs/heads/extra
reject 'no prerequisites' "$FIXTURES/two-refs.bundle" "$SOURCE"
write_bundle "$FIXTURES/thin.bundle" "$REF" "^$C_SHA^"
reject 'no prerequisites' "$FIXTURES/thin.bundle" "$SOURCE"

it 'refuse surplus history'
git -C "$C" commit -qm 'extra commit' --allow-empty || exit 1
write_bundle "$FIXTURES/extra-commit.bundle" "$REF"
git -C "$C" checkout -q --detach "$C_SHA" || exit 1
reject 'exactly an initial pin commit and one install child' "$FIXTURES/extra-commit.bundle" "$SOURCE"
WRONG_INITIAL="$(git -C "$C" commit-tree "$C_SHA^{tree}" -m 'not a fresh pin')" &&
    WRONG_CHILD="$(git -C "$C" commit-tree "$C_SHA^{tree}" -p "$WRONG_INITIAL" -m 'install child')" &&
    git -C "$C" update-ref "$REF" "$WRONG_CHILD" &&
    git -C "$C" bundle create --version=2 "$FIXTURES/wrong-initial.bundle" "$REF" || exit 1
reject 'Initial consumer tree does not match the known pin fixture' "$FIXTURES/wrong-initial.bundle" "$SOURCE"

it 'refuse a changed pin or additional gitlink'
git -C "$C" update-index --cacheinfo "160000,$OTHER_SHA,.product-kit" || exit 1
amend_bundle "$FIXTURES/wrong-pin.bundle"
reject 'Final consumer commit must pin .product-kit' "$FIXTURES/wrong-pin.bundle" "$SOURCE"
git -C "$C" update-index --add --cacheinfo "160000,$H_SHA,extra-source" || exit 1
amend_bundle "$FIXTURES/extra-link.bundle"
reject 'extra gitlink' "$FIXTURES/extra-link.bundle" "$SOURCE"

it 'refuse symlinks, extraneous files and unsafe paths'
ln -s .gitmodules "$C/alias" && git -C "$C" add alias || exit 1
amend_bundle "$FIXTURES/symlink.bundle"
reject 'contains a symlink' "$FIXTURES/symlink.bundle" "$SOURCE"
touch "$C/unused" && git -C "$C" add unused || exit 1
amend_bundle "$FIXTURES/extra-path.bundle"
reject 'does not match the fresh install path inventory' "$FIXTURES/extra-path.bundle" "$SOURCE"
chmod +x "$C/.gitignore" && git -C "$C" add .gitignore || exit 1
amend_bundle "$FIXTURES/executable-scaffold.bundle"
reject 'does not match the fresh install path inventory' "$FIXTURES/executable-scaffold.bundle" "$SOURCE"
touch "$C/unsafe name" && git -C "$C" add 'unsafe name' || exit 1
amend_bundle "$FIXTURES/unsafe-path.bundle"
reject 'unsafe or duplicate path' "$FIXTURES/unsafe-path.bundle" "$SOURCE"

it 'refuse an installer that changes the inert submodule registration'
sed 's/example.invalid/example.org/' "$C/.gitmodules" > "$FIXTURES/changed-gitmodules" &&
    cp "$FIXTURES/changed-gitmodules" "$C/.gitmodules" &&
    git -C "$C" add .gitmodules || exit 1
amend_bundle "$FIXTURES/changed-gitmodules.bundle"
reject 'changed .gitmodules' "$FIXTURES/changed-gitmodules.bundle" "$SOURCE"

it 'refuse the wrong requested profile or missing independent source objects'
reject 'Trusted adoption profile mismatch' "$GOOD" "$SOURCE" --harness claude
reject 'does not supply exact H' "$GOOD" "$OTHER"

it 'refuse broken installation evidence despite a fake candidate checker'
printf '\n# installed copy drift\n' >> "$C/.prdkit/scripts/bash/check-adoption.sh"
git -C "$C" add .prdkit/scripts/bash/check-adoption.sh || exit 1
amend_bundle "$FIXTURES/bad-install.bundle"
reject 'Trusted P rejected the candidate installation evidence' "$FIXTURES/bad-install.bundle" "$SOURCE"
assert_eq '' "$([ -e "$MARKER" ] && echo executed)" 'the trusted verifier never runs the candidate checker'

finish
