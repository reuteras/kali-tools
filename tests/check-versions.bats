#!/usr/bin/env bats
# Tests for bin/check-versions.sh.

load helper

setup() {
    common_setup
    mkdir -p "$ROOT/web"
    # The web server: one file for each repository or package.
    stub curl << 'EOF'
url=${*: -1}
name=${url#https://api.github.com/repos/}
name=${name#https://pypi.org/pypi/}
name=${name%/releases?per_page=100}
name=${name%/json}
cat "$ROOT/web/${name##*/}" 2>/dev/null || exit 22
EOF
    # All tools are pinned to 1.0.0, which is also the newest release.
    pin install-bbot.sh VERSION=1.0.0
    pin install-masstin.sh VERSION=1.0.0 SHA256_LINUX="$(sha a)" COMMIT="$(commit a)"
    pin install-vespasian.sh VERSION=1.0.0 SHA256_AMD64="$(sha b)"
    pin update-capa.sh VERSION=1.0.0 SHA256_AMD64="$(sha c)" SHA256_ARM64="$(sha d)"
    pypi 1.0.0 30
    masstin 1.0.0 30 a
    github vespasian 1.0.0 30 "vespasian_1.0.0_linux_amd64.tar.gz=$(sha b)"
    capa 1.0.0 30 c d
}

ago() { date -u -d "$1 ago" +%Y-%m-%dT%H:%M:%SZ; }

# github NAME VERSION DAYS [FILE=SHA256]...: add a release. FLAGS adds more.
github() {
    local file=$ROOT/web/$1 version=$2 date assets=() item
    date=$(ago "$3 days")
    shift 3
    for item; do assets+=("{\"name\": \"${item%%=*}\", \"digest\": \"sha256:${item#*=}\"}"); done
    [ -f "$file" ] || echo '[]' > "$file"
    jq --argjson new "{\"tag_name\": \"v$version\", \"published_at\": \"$date\",
        \"draft\": false, \"prerelease\": false,
        \"assets\": [$(
        IFS=,
        echo "${assets[*]}"
    )]}" \
        --argjson flags "${FLAGS:-{\}}" '. + [$new + $flags]' "$file" > "$file.new"
    mv "$file.new" "$file"
}

# The commit of the tag is served as the file v<version>.
masstin() {
    github masstin "$1" "$2" "masstin-v$1-linux=$(sha "$3")"
    commit "$3" > "$ROOT/web/v$1"
}
capa() {
    github capa "$1" "$2" "capa-v$1-linux.zip=$(sha "$3")" "capa-v$1-linux-arm64.zip=$(sha "$4")"
}

# pypi VERSION DAYS [YANKED]: add a bbot release.
pypi() {
    local file=$ROOT/web/bbot
    [ -f "$file" ] || echo '{"releases": {"0.0.1": []}}' > "$file"
    jq --arg v "$1" --arg date "$(date -u -d "$2 days ago" +%Y-%m-%dT%H:%M:%S.123456Z)" \
        --argjson yanked "${3:-false}" \
        '.releases[$v] = [{upload_time_iso_8601: $date, yanked: $yanked}]' "$file" > "$file.new"
    mv "$file.new" "$file"
}

check() { run "$REPO/bin/check-versions.sh" "$@"; }

@test "all versions are current" {
    check
    [ "$status" -eq 0 ]
    [ "$output" = "OK        install-bbot.sh: 1.0.0
OK        install-masstin.sh: 1.0.0
OK        install-vespasian.sh: 1.0.0
OK        update-capa.sh: 1.0.0" ]
}

@test "the names and values in the scripts can be read" {
    # The real pins, not the ones from setup.
    for script in install-bbot install-masstin install-vespasian update-capa; do
        grep -qE '^VERSION="[0-9]+(\.[0-9]+)+"$' "$SRC/bin/$script.sh"
    done
}

@test "newer versions are reported, and nothing is changed" {
    pypi 1.10.0 8
    pypi 1.9.0 9
    capa 2.0.0 8 e f
    cp -R "$REPO/bin" "$ROOT/before"
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"OUTDATED  install-bbot.sh: 1.0.0, latest is 1.10.0"* ]]
    [[ "$output" == *"OUTDATED  update-capa.sh: 1.0.0, latest is 2.0.0"* ]]
    diff -r "$ROOT/before" "$REPO/bin"
}

@test "releases are ignored for 7 days" {
    pypi 1.1.0 6
    masstin 1.1.0 6 e
    check
    [ "$status" -eq 0 ]
    masstin 1.0.5 8 f
    check
    [[ "$output" == *"install-masstin.sh: 1.0.0, latest is 1.0.5"* ]]
}

@test "drafts, prereleases, yanked and oddly named releases are ignored" {
    FLAGS='{"draft": true}' masstin 2.0.0 20 e
    FLAGS='{"prerelease": true}' masstin 2.1.0 20 e
    masstin 3.0.0-beta1 20 e
    pypi 2.0.0 20 true
    pypi 3.0.0rc1 20
    check
    [ "$status" -eq 0 ]
}

@test "a version is never downgraded" {
    # Pinned to a release from yesterday, for example a security fix.
    masstin 1.2.0 1 e
    pin install-masstin.sh VERSION=1.2.0 SHA256_LINUX="$(sha e)" COMMIT="$(commit e)"
    check --update
    [ "$status" -eq 0 ]
    [[ "$output" == *"OK        install-masstin.sh: 1.2.0"* ]]
}

@test "--update writes the version and the SHA256 values" {
    capa 2.0.0 8 e f
    cp -R "$REPO/bin" "$ROOT/before"
    check --update
    [ "$status" -eq 0 ]
    [[ "$output" == *"UPDATED   capa from 1.0.0 to 2.0.0"* ]]
    run diff -r "$ROOT/before" "$REPO/bin"
    [ "$(grep '^>' <<< "$output")" = "> VERSION=\"2.0.0\"
> SHA256_AMD64=\"$(sha e)\"
> SHA256_ARM64=\"$(sha f)\"" ]
    check
    [ "$status" -eq 0 ]
}

@test "a pinned SHA256 that differs from the release is an error" {
    pin update-capa.sh SHA256_ARM64="$(sha 9)"
    check --update
    [ "$status" -eq 2 ]
    [[ "$output" == *"SHA256_ARM64 does not match capa-v1.0.0-linux-arm64.zip in mandiant/capa 1.0.0"* ]]
    [[ "$output" != *"OK        update-capa.sh"* ]]
    grep -qF "SHA256_ARM64=\"$(sha 9)\"" "$REPO/bin/update-capa.sh"
}

@test "--update writes the commit of the new tag" {
    masstin 2.0.0 8 e
    check --update
    [ "$status" -eq 0 ]
    grep -qx "COMMIT=\"$(commit e)\"" "$REPO/bin/install-masstin.sh"
    check
    [ "$status" -eq 0 ]
}

@test "a moved tag is an error" {
    commit 9 > "$ROOT/web/v1.0.0"
    check --update
    [ "$status" -eq 2 ]
    [[ "$output" == *"COMMIT does not match v1.0.0 in jupyterj0nes/masstin 1.0.0"* ]]
    grep -qx "COMMIT=\"$(commit a)\"" "$REPO/bin/install-masstin.sh"
}

@test "a tag without a commit is an error" {
    masstin 2.0.0 8 e
    rm "$ROOT/web/v2.0.0"
    check --update
    [ "$status" -eq 2 ]
    [[ "$output" == *"no commit for v2.0.0 in jupyterj0nes/masstin 2.0.0"* ]]
    grep -qx 'VERSION="1.0.0"' "$REPO/bin/install-masstin.sh"
}

@test "a new release without a usable SHA256 is an error" {
    github capa 2.0.0 8 "capa-v2.0.0-linux.zip=$(sha e)"
    github masstin 2.0.0 8 "masstin-v2.0.0-linux=short"
    check --update
    [ "$status" -eq 2 ]
    [[ "$output" == *"no SHA256 for capa-v2.0.0-linux-arm64.zip"* ]]
    [[ "$output" == *"no SHA256 for masstin-v2.0.0-linux"* ]]
    grep -qx 'VERSION="1.0.0"' "$REPO/bin/update-capa.sh"
    grep -qx 'VERSION="1.0.0"' "$REPO/bin/install-masstin.sh"
}

@test "a failed lookup is an error, and the other tools are still checked" {
    rm "$ROOT/web/bbot"
    masstin 2.0.0 8 e
    check
    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR     install-bbot.sh: could not look up the releases of bbot"* ]]
    [[ "$output" == *"OUTDATED  install-masstin.sh"* ]]
}

@test "no usable release is an error" {
    echo '[]' > "$ROOT/web/vespasian"
    check
    [ "$status" -eq 2 ]
    [[ "$output" == *"install-vespasian.sh: found no usable release"* ]]
}

@test "a script without a version is an error" {
    sed -i '/^VERSION=/d' "$REPO/bin/install-bbot.sh"
    check
    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR     install-bbot.sh"* ]]
}

@test "the token is sent to GitHub only" {
    GITHUB_TOKEN=secret check
    [ "$(grep -c "Bearer secret .*https://api.github.com/" "$CALLS")" -eq 4 ]
    [ "$(grep -c secret "$CALLS")" -eq 4 ]
}

@test "unknown options are an error" {
    check --help
    [ "$status" -eq 2 ]
    [[ "$output" == Usage:* ]]
    not_called curl
}
