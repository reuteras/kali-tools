#!/bin/bash
# Compare the versions pinned in the install scripts with the latest upstream
# releases. Exits with 1 if a tool is outdated and 2 if a lookup failed.

set -uo pipefail

BIN_DIR=$(dirname "$(readlink -f "$0")")
STATUS=0

function pinned() {
    sed -n 's/^VERSION="\(.*\)"$/\1/p' "$BIN_DIR/$1"
}

# The latest release page redirects to .../releases/tag/v<version>
function latest-github() {
    local url
    url=$(curl -fsSL --max-time 30 --retry 2 -o /dev/null -w '%{url_effective}' \
        "https://github.com/$1/releases/latest") || return 1
    [[ "$url" == */releases/tag/* ]] || return 1
    url="${url##*/}"
    echo "${url#v}"
}

function latest-pypi() {
    curl -fsSL --max-time 30 --retry 2 "https://pypi.org/pypi/$1/json" |
        python3 -c 'import json, sys; print(json.load(sys.stdin)["info"]["version"])'
}

function latest() {
    case "$1" in
    github) latest-github "$2" ;;
    pypi) latest-pypi "$2" ;;
    *) return 1 ;;
    esac
}

# Usage: check <install script> <github|pypi> <repository or package>
function check() {
    local current newest
    current=$(pinned "$1")
    if [[ -z "$current" ]] || ! newest=$(latest "$2" "$3") || [[ -z "$newest" ]]; then
        echo "ERROR     $1: could not compare versions for $3" >&2
        STATUS=2
    elif [[ "$current" == "$newest" ]]; then
        echo "OK        $1: $current"
    else
        echo "OUTDATED  $1: $current, latest is $newest"
        [[ "$STATUS" -eq 2 ]] || STATUS=1
    fi
}

check install-bbot.sh pypi bbot
check install-masstin.sh github jupyterj0nes/masstin
check install-vespasian.sh github praetorian-inc/vespasian
check update-capa.sh github mandiant/capa

exit "$STATUS"
