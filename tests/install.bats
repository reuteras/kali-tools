#!/usr/bin/env bats
# Tests for the scripts that download or build pinned tools.
# shellcheck disable=SC2016 # code for the stubs is in single quotes

load helper

setup() {
    common_setup
    export ARCH=x86_64
    stub uname <<< 'echo "$ARCH"'
    stub sudo < /dev/null
    stub cargo < /dev/null
    stub go < /dev/null
    stub chromium < /dev/null
    # Downloads: $ROOT/file.
    stub curl << 'EOF'
while [ "$1" != -o ]; do shift; done
cp "$ROOT/file" "$2"
EOF
    stub unzip << 'EOF'
while [ "$1" != -d ]; do shift; done
cp "$ROOT/file" "$2/capa"
EOF
    printf '#!/bin/sh\necho "capa ${CAPA_VERSION:-1.0.0}"\n' > "$ROOT/file"
}

file_sha() { sha256sum "$ROOT/file" | cut -d' ' -f1; }

@test "masstin: the pinned file is installed" {
    pin install-masstin.sh VERSION=1.0.0 SHA256_LINUX="$(file_sha)"
    run "$REPO/bin/install-masstin.sh"
    [ "$status" -eq 0 ]
    called "/jupyterj0nes/masstin/releases/download/v1.0.0/masstin-v1.0.0-linux"
    cmp "$ROOT/file" "$HOME/bin/masstin"
    [ -x "$HOME/bin/masstin" ]
}

@test "vespasian: the pinned file is installed" {
    cp "$ROOT/file" "$ROOT/vespasian"
    tar -czf "$ROOT/file" -C "$ROOT" vespasian
    pin install-vespasian.sh VERSION=1.0.0 SHA256_AMD64="$(file_sha)"
    run "$REPO/bin/install-vespasian.sh"
    [ "$status" -eq 0 ]
    called "/praetorian-inc/vespasian/releases/download/v1.0.0/vespasian_1.0.0_linux_amd64.tar.gz"
    cmp "$ROOT/vespasian" "$HOME/bin/vespasian"
    not_called sudo
}

@test "capa: the pinned file for the architecture is installed" {
    pin update-capa.sh VERSION=1.0.0 SHA256_AMD64="$(file_sha)" SHA256_ARM64="$(sha 9)"
    run "$REPO/bin/update-capa.sh"
    [ "$status" -eq 0 ]
    called "/mandiant/capa/releases/download/v1.0.0/capa-v1.0.0-linux.zip"
    [ -x "$HOME/bin/capa" ]

    rm "$HOME/bin/capa"
    pin update-capa.sh SHA256_AMD64="$(sha 9)" SHA256_ARM64="$(file_sha)"
    ARCH=aarch64 run "$REPO/bin/update-capa.sh"
    [ "$status" -eq 0 ]
    called "/capa-v1.0.0-linux-arm64.zip"
    [ -x "$HOME/bin/capa" ]
}

@test "capa: only another version is replaced" {
    pin update-capa.sh VERSION=1.0.0 SHA256_AMD64="$(file_sha)"
    mkdir "$HOME/bin"
    install -m 755 "$ROOT/file" "$HOME/bin/capa"
    run "$REPO/bin/update-capa.sh"
    [ "$status" -eq 0 ]
    not_called curl
    CAPA_VERSION=11.0.0 run "$REPO/bin/update-capa.sh"
    [ "$status" -eq 0 ]
    called curl
}

@test "a file with another SHA256 is not installed" {
    pin install-masstin.sh SHA256_LINUX="$(sha 9)"
    pin install-vespasian.sh SHA256_AMD64="$(sha 9)"
    pin update-capa.sh SHA256_AMD64="$(sha 9)"
    for script in install-masstin install-vespasian update-capa; do
        run "$REPO/bin/$script.sh"
        [ "$status" -ne 0 ]
        [[ "$output" == *"did NOT match"* ]]
    done
    [ -z "$(ls "$HOME/bin")" ]
}

@test "arm64: the pinned commit or version is built" {
    export ARCH=aarch64
    pin install-masstin.sh VERSION=1.0.0 COMMIT="$(commit a)"
    pin install-vespasian.sh VERSION=1.0.0
    run "$REPO/bin/install-masstin.sh"
    [ "$status" -eq 0 ]
    called "cargo install --locked --root $HOME/.local --git https://github.com/jupyterj0nes/masstin --rev $(commit a)"
    run "$REPO/bin/install-vespasian.sh"
    [ "$status" -eq 0 ]
    called "go install github.com/praetorian-inc/vespasian/cmd/vespasian@v1.0.0"
    not_called curl
}

@test "other architectures are an error" {
    for script in install-masstin install-vespasian update-capa; do
        ARCH=riscv64 run "$REPO/bin/$script.sh"
        [ "$status" -eq 1 ]
        [[ "$output" == *"Unsupported architecture: riscv64"* ]]
    done
    not_called curl
}

@test "bbot: the pinned version is installed" {
    stub pipx < /dev/null
    pin install-bbot.sh VERSION=1.0.0
    run "$REPO/bin/install-bbot.sh"
    [ "$status" -eq 0 ]
    called "pipx install --force bbot==1.0.0"
}
