#!/usr/bin/env bats
# Tests for bin/create-update-pr.sh, with a real Git repository.

load helper

TITLE="Update bbot to 3.0.0, capa to 11.0.0"

setup() {
    common_setup
    export GIT_CONFIG_GLOBAL=$ROOT/gitconfig GIT_CONFIG_SYSTEM=/dev/null
    git config --global user.name test
    git config --global user.email test@example.com
    git config --global init.defaultBranch main
    cat > "$REPO/bin/check-versions.sh" << 'EOF'
#!/bin/bash
echo "check-versions.sh $*" >>"$CALLS"
echo "OK        install-masstin.sh: 1.0.0"
if [[ -z "${NO_UPDATES:-}" ]]; then
    echo "UPDATED   bbot from 1.0.0 to 3.0.0"
    echo "UPDATED   capa from 10.0.0 to 11.0.0"
    echo "# new" >>"$(dirname "$0")/install-bbot.sh"
fi
exit "${CHECK_RC:-0}"
EOF
    git init -q --bare "$ROOT/origin.git"
    git -C "$REPO" init -q
    git -C "$REPO" remote add origin "$ROOT/origin.git"
    git -C "$REPO" add .
    git -C "$REPO" commit -q -m first
    git -C "$REPO" push -q origin main
    # $KNOWN: titles of all pull requests, $OPEN: number of the open one.
    stub gh << 'EOF'
case "$*" in
"pr list "*"--state all"*) [[ -z "${KNOWN:-}" ]] || echo "$KNOWN" ;;
"pr list "*"--state open"*) echo "${OPEN:-}" ;;
esac
EOF
}

create() { run "$REPO/bin/create-update-pr.sh"; }
pushed() { git -C "$ROOT/origin.git" rev-parse -q --verify automation/pinned-versions; }
not_pushed() { ! pushed; }

@test "no updates: nothing is pushed" {
    NO_UPDATES=1 create
    [ "$status" -eq 0 ]
    not_called "gh "
    not_pushed
}

@test "updates are pushed in a new pull request" {
    create
    [ "$status" -eq 0 ]
    called "check-versions.sh --update"
    called "gh pr create --base main --head automation/pinned-versions --title $TITLE --body"
    called "- bbot from 1.0.0 to 3.0.0"
    called "- capa from 10.0.0 to 11.0.0"
    not_called "gh pr edit"
    called "gh workflow run linter.yml --ref automation/pinned-versions"
    pushed
    [ "$(git -C "$ROOT/origin.git" log -1 --format='%s|%an' automation/pinned-versions)" \
        = "$TITLE|github-actions[bot]" ]
    [ "$(git -C "$ROOT/origin.git" diff --name-only main automation/pinned-versions)" \
        = bin/install-bbot.sh ]
}

@test "an open pull request with other versions is changed" {
    git -C "$REPO" push -q origin main:automation/pinned-versions
    git -C "$REPO" commit -q --allow-empty -m "newer main"
    KNOWN="Update bbot to 2.0.0" OPEN=7 create
    [ "$status" -eq 0 ]
    called "gh pr edit 7 --title $TITLE --body"
    not_called "gh pr create"
    called "gh workflow run"
    [ "$(git -C "$ROOT/origin.git" log -1 --format=%s automation/pinned-versions)" = "$TITLE" ]
}

@test "the branch from an earlier run is replaced" {
    git -C "$REPO" switch -q -c old
    git -C "$REPO" commit -q --allow-empty -m "old update"
    git -C "$REPO" push -q origin old:automation/pinned-versions
    git -C "$REPO" switch -q main
    create
    [ "$status" -eq 0 ]
    [ "$(git -C "$ROOT/origin.git" rev-list --count automation/pinned-versions)" -eq 2 ]
}

@test "updates that were already proposed or closed are skipped" {
    KNOWN="Something else
$TITLE" create
    [ "$status" -eq 0 ]
    [[ "$output" == *"already a pull request: $TITLE"* ]]
    not_called "gh pr create"
    not_called "gh workflow"
    not_pushed
}

@test "a longer title is not the same update" {
    KNOWN="$TITLE, masstin to 2.0.0" create
    called "gh pr create"
}

@test "a failed lookup does not stop the other updates, but fails the run" {
    NO_UPDATES=1 CHECK_RC=2 create
    [ "$status" -eq 2 ]
    CHECK_RC=2 create
    [ "$status" -eq 2 ]
    called "gh pr create"
    CHECK_RC=2 KNOWN=$TITLE create
    [ "$status" -eq 2 ]
}
