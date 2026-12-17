#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

WF="$PK_ROOT/.github/workflows/source-gate-shadow.yml"
GATE="$PK_ROOT/scripts/maintainer/source_gate_shadow.py"
[ -f "$WF" ] && [ -f "$GATE" ] || { echo "Missing shadow source gate"; exit 1; }

job() {
    awk -v name="$1" '/^jobs:/ { jobs = 1 }
        jobs && /^  [a-z]+:$/ { active = ($1 == name ":") }
        active { print }' "$WF"
}

it 'trusted entry and least privilege'
assert_eq 'on:
  workflow_run:
    workflows: [CI]
    types: [completed]
  workflow_dispatch:
    inputs:
      pr:
        description: Open pull request number (dispatch from main)
        type: number
        required: true' "$(awk '/^on:/{found=1} found && NF==0{exit} found{print}' "$WF")" 'only CI completions and numbered dispatches'
assert_eq 'permissions: {}' "$(grep '^permissions:' "$WF")" 'no workflow token permissions'
assert_eq '    permissions:
      actions: read
      contents: read
      pull-requests: read' "$(job bind | grep -E '^    permissions:|^      (actions|contents|pull-requests):')" 'Bind has read-only scopes'
assert_eq '' "$(grep -nE '^[[:space:]]*pull_request(_target)?:|secrets\.|environment:|GITHUB_ENV|:[[:space:]]*write([-[:space:]]|$)|actions/cache' "$WF" || true)" 'no PR trigger, secrets, environments, exported commands, cache or writes'
assert_eq '' "$(grep -nE 'uses:' "$WF" | grep -vE '@[0-9a-f]{40} # v[0-9]+(\.[0-9]+)*$' || true)" 'all actions pinned with version comments'
assert_eq 1 "$(grep -c 'persist-credentials: false$' "$WF")" 'Bind does not persist checkout credentials'
assert_eq 3 "$(grep -c 'github\.token' "$WF")" 'only the three trusted API readers receive the job token'
assert_contains "$(job bind)" 'SHADOW_READ_TOKEN:' 'token is scoped to the binding script'
assert_contains "$(cat "$WF")" 'github.event.workflow_run.pull_requests[0].number' 'wake-up concurrency uses the PR number'
assert_contains "$(cat "$WF")" "format('pr-{0}', inputs.pr)" 'dispatch uses the same PR group'
assert_eq "    if: github.event_name == 'workflow_dispatch' || github.event.workflow_run.event == 'pull_request'" "$(job bind | grep -E '^    if:' || true)" 'non-PR CI wakes skip Bind at job level'
for phase in bind review install verify; do
    assert_contains "$(job "$phase")" 'runs-on: ubuntu-24.04' "$phase runs on a GitHub-hosted runner"
    assert_contains "$(job "$phase")" 'timeout-minutes:' "$phase has a timeout"
done

it 'only the sandbox runs H and only its current attempt artifact reaches Verify'
assert_eq '    permissions: {}' "$(job install | grep '^    permissions:')" 'Install has no token scopes'
assert_not_contains "$(job install)" 'SHADOW_READ_TOKEN' 'no API credential in the installer job'
for phase in review verify; do
    assert_eq '    permissions:
      contents: read
      pull-requests: read' "$(job "$phase" | sed -n '/^    permissions:/,/^    steps:/p' | sed '$d')" "$phase can only read the PR and contents"
    # shellcheck disable=SC2016
    assert_contains "$(job "$phase")" 'SHADOW_READ_TOKEN: ${{ github.token }}' "$phase has its own read token"
done
for phase in review install verify; do
    # shellcheck disable=SC2016 # Match the workflow's literal shell variable.
    assert_contains "$(job "$phase")" 'checkout -q --detach "$BOUND_P"' "$phase checks out P anonymously"
    assert_not_contains "$(job "$phase")" 'actions/checkout@' "$phase does not use a checkout token"
done
assert_eq '    needs: bind' "$(job review | grep '^    needs:')" 'receiving review needs no installation'
assert_contains "$(job review)" 'source_gate_shadow.py" review' 'P evaluates receiving obligations independently'
assert_not_contains "$(job review)" 'artifact' 'no installer handoff to receiving review'
assert_contains "$(job install)" 'source_gate_shadow.py" install' 'the host calls the trusted wrapper'
assert_not_contains "$(job install)" 'scripts/init.sh' 'the workflow does not invoke H directly'
assert_eq 1 "$(grep -c 'actions/upload-artifact@' "$WF")" 'only one upload'
assert_contains "$(job install)" 'archive: false' 'the handoff contains one raw bundle'
assert_not_contains "$(job verify)" 'actions/download-artifact@' 'Verify does not use the unbounded downloader'
# shellcheck disable=SC2016 # Literal GitHub Actions expressions.
for line in 'ARTIFACT_ID: ${{ needs.install.outputs.artifact-id }}' \
    'ARTIFACT_ATTEMPT: ${{ needs.install.outputs.artifact-attempt }}' \
    'ARTIFACT_DIGEST: ${{ needs.install.outputs.artifact-digest }}' \
    "await exec.exec('python3', ['-IB', gate, 'verify'])"; do
    assert_contains "$(job verify)" "$line" 'the trusted adapter handles the exact Install receipt'
done
assert_contains "$(job verify)" 'github-token: unused' 'the action API client is unused'
assert_eq '' "$(grep -nE 'GITHUB_ENV|GITHUB_PATH|actions/runs/.*/artifacts' "$GATE" || true)" \
    'no workflow environment-file writes or upstream artifact lookup'
for arg in --network=none --read-only --cap-drop=ALL --security-opt=no-new-privileges \
    --pids-limit --memory --tmpfs --log-driver=none --ulimit; do
    assert_contains "$(cat "$GATE")" "$arg" "sandbox includes $arg"
done
assert_contains "$(cat "$GATE")" 'work.git(repo, "-c", "http.followRedirects=false", "fetch"' 'fetch uses a fixed public origin'

it 'bind, artifact receipt and bounded download fixtures'
run python3 -IB "$TESTS_DIR/source-gate-shadow-fixtures.py" "$GATE"
assert_eq 0 "$STATUS" "shadow fixtures: $OUTPUT"
printf '%s\n' "$OUTPUT"

it 'optional local Docker smoke'
if [ "$(uname -s)" != Linux ] || ! command -v docker >/dev/null 2>&1 ||
    ! docker info --format '{{.ServerVersion}}' >/dev/null 2>&1; then
    echo '  SKIP Docker smoke: Linux Docker daemon unavailable'
    _ok 'Docker smoke skip counted'
elif [ "${PRDKIT_SHADOW_DOCKER_SMOKE:-0}" != 1 ]; then
    echo '  SKIP Docker smoke: set PRDKIT_SHADOW_DOCKER_SMOKE=1 to run locally'
    _ok 'Docker smoke skip counted'
else
    run python3 -IB "$TESTS_DIR/source-gate-shadow-fixtures.py" "$GATE" docker
    assert_eq 0 "$STATUS" "sandboxed fixture installs and verifies: $OUTPUT"
    assert_not_contains "$OUTPUT" 'candidate-output-marker' 'the host does not echo candidate output'
    printf '%s\n' "$OUTPUT"
fi

finish
