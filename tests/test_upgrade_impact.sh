#!/usr/bin/env bash
# Product-Kit covers: P4.B-07 P4.I-01 R-05 R-13
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export GIT_ALLOW_PROTOCOL='' GIT_NO_LAZY_FETCH=1
impact="$PK_ROOT/scripts/maintainer/upgrade-impact.sh"

# Optional rehearsal with real releases: ordinary CI checkouts need no tags.
if [ "${1:-}" = --releases ]; then
    objects="$(git -C "$PK_ROOT" rev-parse --path-format=absolute --git-path objects)" || exit 1
    for pair in '3.8.1 3.13.0' '3.10.0 3.12.1'; do
        read -r old new <<< "$pair"
        for host in none github; do
            it "copy upgrade $old to $new ($host)"
            project="$_SCRATCH_CWD/$host-$old"
            git init -q "$project" || exit 1
            cd "$project" || exit 1
            git config user.name Fixture
            git config user.email test@example.invalid
            git init -q .product-kit || exit 1
            echo "$objects" > .product-kit/.git/objects/info/alternates
            printf '[submodule ".product-kit"]\n\tpath = .product-kit\n\turl = https://example.invalid/kit.git\n' > .gitmodules
            installer=.product-kit/scripts/init.sh
            for pin in "$old" "$new"; do
                sha="$(git -C "$PK_ROOT" rev-parse --verify "v$pin^{commit}")" || exit 1
                git -C .product-kit checkout -q --detach "$sha" || exit 1
                git update-index --add --cacheinfo "160000,$sha,.product-kit" || exit 1
                snapshot_upgrade_fixture "$project" || exit 1
                if [ "$pin" = "$old" ]; then
                    bash "$installer" --copy --host "$host" >/dev/null || exit 1
                    fill_seeded_policy "$project" || exit 1
                    echo 'Local template' >> .prdkit/templates/change-template.md
                    snapshot_upgrade_fixture "$project" || exit 1
                    run bash "$impact" --target . --to "$new"
                    assert_eq 0 "$STATUS" "$OUTPUT"
                    assert_contains "$OUTPUT" "host: $host"
                    assert_eq '' "$(git status --porcelain)"
                else
                    run bash "$installer" --check
                    assert_eq 1 "$STATUS" "$OUTPUT"
                    assert_contains "$OUTPUT" OUTDATED
                    assert_eq '' "$(git status --porcelain)"
                    bash "$installer" --upgrade >/dev/null || exit 1
                    snapshot_upgrade_fixture "$project" || exit 1
                    assert_contains "$(cat .prdkit/templates/change-template.md)" 'Local template'
                    assert_contains "$(cat .prdkit/memory/constitution.md)" 'Demo constitution'
                    run bash "$PK_ROOT/scripts/check-adoption.sh" --repo "$project" --head HEAD --json
                    assert_eq 0 "$STATUS" "$OUTPUT"
                    assert_eq "$sha" "$(jq -r '.source_revision' <<< "$OUTPUT")"
                    assert_eq "$host" "$(jq -r '.host' <<< "$OUTPUT")"
                fi
            done
        done
    done
    finish
fi

it 'source-only preview includes every crossed release, excluding the starting and later pins'
run bash "$impact" --from v3.9.0 --to 3.12.1
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '3.10.0
3.11.0
3.12.0
3.12.1' "$(awk -F: '/^[0-9]/ {print $1}' <<< "$OUTPUT")"
assert_contains "$OUTPUT" 'trusted checker'
assert_not_contains "$OUTPUT" 'Binding policies'
run bash "$impact" --from 3.8.0 --to "$(cat "$PK_ROOT/VERSION")"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'squash queues'
assert_contains "$OUTPUT" 'Binding policies'
assert_contains "$OUTPUT" 'Tested jumps: 3.8.1 → 3.13.0'
run bash "$impact" --from 0.9.0 --to 3.13.0
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'complete 1.x first'
for from in 3.13.0 3.11.1; do
    run bash "$impact" --from "$from" --to 3.12.1
    assert_eq 1 "$STATUS" 'no downgrade or invented release'
done

it 'project preview reads the starting manifest, preserves overrides and refuses unsafe jumps'
use_gh_stub || exit 1
for host in none github; do
    project="$(make_project)" || exit 1
    track_tmp "$project"
    cd "$project" || exit 1
    # Model the old version without needing release history in a shallow checkout.
    echo 3.10.0 > .product-kit/VERSION
    bash .product-kit/scripts/init.sh --host "$host" >/dev/null || exit 1
    fill_seeded_policy "$project" || exit 1
    echo 'Local template' >> .prdkit/templates/change-template.md
    echo 3.13.0 > .product-kit/VERSION
    snapshot_upgrade_fixture "$project" || exit 1
    run bash "$impact" --target . --to 3.10.0
    assert_eq 0 "$STATUS"
    assert_contains "$OUTPUT" 'Stay pinned'
    for form in empty crlf; do
        config=.prdkit/memory/config.md
        : > "$config"
        if [ "$form" = crlf ]; then printf '## Configuration\r\n- adoption-pin: %040d\r\n' 1 > "$config"; fi
        before="$(git hash-object --no-filters "$config")" || exit 1
        run bash "$impact" --target . --to 3.12.1
        assert_eq 1 "$STATUS" "$host: refuse $form configuration before upgrading"
        assert_contains "$OUTPUT" '.prdkit/memory/config.md'
        assert_contains "$OUTPUT" 'non-empty LF-terminated text'
        assert_not_contains "$OUTPUT" 'Local restriction:'
        assert_eq "$before" "$(git hash-object --no-filters "$config")" 'leave the configuration untouched'
    done
    printf '## Configuration\n- adoption-pin: %040d\n' 1 > .prdkit/memory/config.md
    snapshot_upgrade_fixture "$project" || exit 1
    run bash "$impact" --target . --to 3.13.0
    assert_eq 0 "$STATUS" "$OUTPUT"
    assert_contains "$OUTPUT" "host: $host"
    assert_contains "$OUTPUT" '3.11.0:'
    assert_contains "$OUTPUT" 'review adoption-pin'
    assert_eq '' "$(git status --porcelain)"
    printf '\n## Binding  Policies\nKeep this rule.\n' >> .prdkit/memory/constitution.md
    run bash "$impact" --target . --to 3.13.0
    assert_eq 1 "$STATUS"
    assert_contains "$OUTPUT" 'trusted branch under the old kit first'
    assert_contains "$(cat .prdkit/memory/constitution.md)" 'Keep this rule.'
    run bash "$impact" --target . --to 3.12.1
    assert_eq 0 "$STATUS" 'later prerequisites do not block earlier destinations'
    echo 'phase: copying' > .prdkit/.install-state
    run bash "$impact" --target . --to 3.12.1
    assert_eq 1 "$STATUS"
    assert_contains "$OUTPUT" 'same source'
    assert_file .prdkit/.install-state
    rm .prdkit/.install-state
    echo 'Local edit' >> .prdkit/scripts/bash/status.sh
    run bash "$impact" --target . --to 3.12.1
    assert_eq 1 "$STATUS"
    assert_contains "$OUTPUT" 'Kit-owned content drift'
    echo 'version: 3.8.1' >> .prdkit/.manifest
    run bash "$impact" --target . --to 3.12.1
    assert_eq 1 "$STATUS"
    assert_contains "$OUTPUT" 'invalid .prdkit/.manifest'
done
assert_eq '' "$(cat "$GH_STUB_DIR/requests")" 'no host reads'

it 'a missing intermediate summary cannot silently shorten a jump'
mkdir .product-kit/docs || exit 1
cp "$PK_ROOT/CHANGELOG.md" .product-kit/ || exit 1
sed '/^| 3\.12\.0 /d' "$PK_ROOT/docs/upgrade.md" > .product-kit/docs/upgrade.md
run bash .product-kit/scripts/maintainer/upgrade-impact.sh --from 3.10.0 --to 3.13.0
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'incomplete range'
finish
