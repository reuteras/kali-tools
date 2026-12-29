#!/bin/bash
# Compare the versions and SHA256 values pinned in the install scripts with the
# upstream releases. Releases newer than 7 days are ignored, as in
# .github/dependabot.yml, and a version is never downgraded.
#
# Usage: check-versions.sh [--update]
#   --update  write new versions and SHA256 values to the install scripts
#
# Exits with 1 if a tool is outdated (not with --update) and 2 on errors. Set
# GITHUB_TOKEN to avoid the rate limit for anonymous GitHub API requests.

set -uo pipefail

COOLDOWN_DAYS=7

BIN_DIR=$(dirname "$(readlink -f "$0")")
CUTOFF=$(date -u -d "$COOLDOWN_DAYS days ago" +%Y-%m-%dT%H:%M:%SZ)
STATUS=0
UPDATE=false

case "${1:-}" in
"") ;;
--update) UPDATE=true ;;
*)
    echo "Usage: $0 [--update]" >&2
    exit 2
    ;;
esac

if ! command -v jq > /dev/null 2>&1; then
    echo "jq is required: sudo apt-get install jq" >&2
    exit 2
fi

function fetch() {
    curl -fsSL --max-time 30 --retry 2 "$@"
}

# Print the releases as [{version, date, digests: {<file name>: <digest>}}]
function releases() {
    local auth=()
    case "$1" in
    github)
        [[ -z "${GITHUB_TOKEN:-}" ]] || auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
        fetch "${auth[@]}" "https://api.github.com/repos/$2/releases?per_page=100" |
            jq '[.[] | select((.draft or .prerelease) | not) | {
                version: (.tag_name | ltrimstr("v")),
                date: .published_at,
                digests: ([.assets[] | {(.name): .digest}] | add // {})
            }]'
        ;;
    pypi)
        fetch "https://pypi.org/pypi/$2/json" |
            jq '[.releases | to_entries[]
                | select((.value | length > 0) and (.value | all(.yanked | not))) | {
                    version: .key,
                    date: (.value | map(.upload_time_iso_8601) | min | sub("\\.[0-9]+Z$"; "Z")),
                    digests: {}
                }]'
        ;;
    *) return 1 ;;
    esac
}

function pinned() {
    sed -n "s/^$2=\"\(.*\)\"\$/\1/p" "$BIN_DIR/$1"
}

function error() {
    echo "ERROR     $*" >&2
    STATUS=2
}

# Usage: check <install script> <github|pypi> <repository or package>
#            [<SHA256 variable>=<release file, {} is the version>]...
function check() {
    local script="$1" source="$2" name="$3"
    shift 3
    local current newest target json item file sha256 edits=()

    current=$(pinned "$script" VERSION)
    if [[ -z "$current" ]] || ! json=$(releases "$source" "$name"); then
        error "$script: could not look up the releases of $name"
        return
    fi

    newest=$(jq -r --arg cutoff "$CUTOFF" '.[]
        | select(.date <= $cutoff and (.version | test("^[0-9]+(\\.[0-9]+)*$")))
        | .version' <<< "$json" | sort -V | tail -n 1)
    if [[ -z "$newest" ]]; then
        error "$script: found no usable release of $name"
        return
    fi

    # Never downgrade, for example when the pinned version is in the cooldown
    target=$(printf '%s\n' "$current" "$newest" | sort -V | tail -n 1)

    for item in "$@"; do
        file="${item#*=}"
        file="${file//\{\}/$target}"
        sha256=$(jq -r --arg version "$target" --arg file "$file" \
            'first(.[] | select(.version == $version)) | .digests[$file] // ""' <<< "$json")
        sha256="${sha256#sha256:}"
        if [[ ! "$sha256" =~ ^[0-9a-f]{64}$ ]]; then
            error "$script: no SHA256 for $file in $name $target"
            return
        fi
        if [[ "$target" == "$current" && "$sha256" != "$(pinned "$script" "${item%%=*}")" ]]; then
            error "$script: ${item%%=*} does not match $file in $name $target"
            return
        fi
        edits+=(-e "s/^${item%%=*}=\".*\"\$/${item%%=*}=\"$sha256\"/")
    done

    if [[ "$target" == "$current" ]]; then
        echo "OK        $script: $current"
    elif [[ "$UPDATE" == true ]]; then
        sed -i -e "s/^VERSION=\".*\"\$/VERSION=\"$target\"/" "${edits[@]}" "$BIN_DIR/$script"
        echo "UPDATED   ${name##*/} from $current to $target"
    else
        echo "OUTDATED  $script: $current, latest is $target"
        [[ "$STATUS" -eq 2 ]] || STATUS=1
    fi
}

check install-bbot.sh pypi bbot
check install-masstin.sh github jupyterj0nes/masstin \
    "SHA256_LINUX=masstin-v{}-linux"
check install-vespasian.sh github praetorian-inc/vespasian \
    "SHA256_AMD64=vespasian_{}_linux_amd64.tar.gz"
check update-capa.sh github mandiant/capa \
    "SHA256_AMD64=capa-v{}-linux.zip" \
    "SHA256_ARM64=capa-v{}-linux-arm64.zip"

exit "$STATUS"
