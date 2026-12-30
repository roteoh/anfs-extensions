#!/usr/bin/env bats
# roteoh/gwscli: gwscli from mise (the http backend, a checksum per platform), telemetry off, and
# the package's shape. Offline: nothing is installed or downloaded.
#
#   bats packages/gwscli/tests </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)

setup() {
  PKG="$BATS_TEST_DIRNAME/.."
  TOML="$PKG/home/.config/mise/conf.d/gwscli.toml"
  T='.tools."http:gwscli"'
}

toml() { yq -p toml -o yaml -r "$1" "$TOML"; }

@test "gwscli.toml: gwscli from the http backend, an exact version, a raw binary named gwscli" {
  run toml "$T.version"
  [[ "$output" =~ ^[0-9]+\.[0-9]+\.[0-9]+(\.[0-9]+)?$ ]]
  [ "$(toml "$T.bin")" = gwscli ]
  [ "$(toml "$T.format")" = raw ]
}

@test "gwscli.toml: macOS arm64 and Linux amd64 and arm64, each Google's URL, a sha256 and a size" {
  local platform dir
  for platform in macos-arm64:macos_silicon linux-x64:linux linux-arm64:linux_arm64; do
    dir=${platform#*:} platform=${platform%%:*}
    [ "$(toml "$T.platforms.\"$platform\".url")" = "https://dl.google.com/workspace-cli/$dir/gwscli" ]
    [[ "$(toml "$T.platforms.\"$platform\".checksum")" =~ ^sha256:[0-9a-f]{64}$ ]]
    [[ "$(toml "$T.platforms.\"$platform\".size")" =~ ^[0-9]+$ ]]
  done
  # no URL but the platforms' (a top-level one would serve a platform not pinned)
  [ "$(toml "$T.url")" = null ]
}

@test "gwscli.toml: telemetry off for every gwscli mise runs" {
  [ "$(toml '.env.GWSCLI_TELEMETRY_ENABLED')" = 0 ]
}

@test "package.yml: depends on mise, a layer, no skill with its reason, macOS and Linux" {
  [ "$(yq -r '.depends[]' "$PKG/package.yml")" = mise ]
  [ "$(yq -r '.meta.layer' "$PKG/package.yml")" = common ]
  run yq -r '.meta.no_skill' "$PKG/package.yml"
  [ -n "$output" ] && [ "$output" != null ]
  [ "$(yq -r '.platforms | join(",")' "$PKG/package.yml")" = macos,linux ]
}

@test "package.yml: the account map is copied once (files:), never linked, and holds no account" {
  [ "$(yq -r '.files[]' "$PKG/package.yml")" = .config/anfs/tools/gwscli-as/accounts.yml ]
  [ "$(yq -r '.accounts | length' "$PKG/home/.config/anfs/tools/gwscli-as/accounts.yml")" = 0 ]
}

@test "nothing in the package names a real account: no email address, no op:// but placeholders" {
  run grep -rEn '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[a-z]{2,}' "$PKG" --exclude-dir=tests
  [ "$status" -eq 1 ]
  run bash -c "grep -rhoE 'op://[^ \"]+' '$PKG' --exclude-dir=tests | grep -v -e '^op://<vault>/' -e '^op://?\\*'"
  [ "$status" -eq 1 ]
}
