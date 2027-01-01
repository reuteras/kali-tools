# shellcheck shell=bash
# Shared setup for the bats tests. Each test works on a copy of bin/ in a
# temporary directory. Stubs log how they are called to $CALLS and replace
# everything that would reach the network or change the system.
# shellcheck disable=SC2016 # code for the stubs is in single quotes

SRC=$(cd "$BATS_TEST_DIRNAME/.." && pwd)

# stub NAME <<BODY: a command that logs its call and then runs BODY.
stub() {
    {
        echo '#!/bin/bash'
        echo 'echo "${0##*/} $*" >>"$CALLS"'
        cat
    } > "$ROOT/stubs/$1"
    chmod +x "$ROOT/stubs/$1"
}

common_setup() {
    export ROOT=$BATS_TEST_TMPDIR/root
    export CALLS=$ROOT/calls HOME=$ROOT/home
    REPO=$ROOT/repo
    mkdir -p "$ROOT/stubs" "$HOME" "$REPO"
    cp -R "$SRC/bin" "$REPO/bin"
    : > "$CALLS"
    PATH=$ROOT/stubs:$PATH
    unset GITHUB_TOKEN GH_TOKEN
}

# pin SCRIPT NAME=VALUE...: change the values set in an install script.
pin() {
    local script=$REPO/bin/$1 item
    shift
    for item; do
        grep -q "^${item%%=*}=" "$script" || return 1
        sed -i "s/^${item%%=*}=.*/${item%%=*}=\"${item#*=}\"/" "$script"
    done
}

called() { grep -qF -- "$1" "$CALLS"; }
not_called() { ! called "$1"; }

# sha CHARACTER: a made-up SHA256 value.
sha() { printf "$1%.0s" {1..64}; }

# commit CHARACTER: a made-up commit hash.
commit() { printf "$1%.0s" {1..40}; }
