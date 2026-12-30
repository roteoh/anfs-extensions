#!/usr/bin/env bats
# roteoh/gcloud: gcloud from mise, pinned, its toml the one mise reads. Offline: nothing is installed.
#
#   bats packages/gcloud/tests </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)

setup() { PKG="$BATS_TEST_DIRNAME/.."; TOML="$PKG/home/.config/mise/conf.d/gcloud.toml"; }

@test "gcloud.toml: gcloud from mise, pinned to an exact version" {
  run grep -x '\[tools\]' "$TOML"
  [ "$status" -eq 0 ]
  run grep -E -x 'gcloud = "[0-9]+\.[0-9]+\.[0-9]+"' "$TOML"
  [ "$status" -eq 0 ]
}

@test "package.yml: depends on mise, the package that brings it" {
  run yq -r '.depends[]' "$PKG/package.yml"
  [ "$status" -eq 0 ]
  [ "$output" = mise ]
}

@test "package.yml: a layer and no skill, with its reason" {
  run yq -r '.meta.layer' "$PKG/package.yml"
  [ "$output" = common ]
  run yq -r '.meta.no_skill' "$PKG/package.yml"
  [ -n "$output" ] && [ "$output" != null ]
}
