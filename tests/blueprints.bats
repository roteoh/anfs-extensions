#!/usr/bin/env bats
# roteoh's blueprints: each passes pim validate, and each implementation's tofu init, tofu validate
# and tofu test (its mock-provider suite), with pim's pinned OpenTofu. Copied from anfs's pim suite
# ("every implementation"), as pim-blueprints asks of a source with no runner from pim. The
# OpenTofu registry is reached for the providers; nothing reaches a provider's service.
#
#   bats tests/blueprints.bats </dev/null

unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)

TOFU_PIN="opentofu@1.13.9"   # pim's PIM_PIN_TOFU (lib/anfs/tools/pim/tofu.sh)

setup() {
  SRC=$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)
  T="$BATS_TEST_TMPDIR"
  export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$HOME/.cache/anfs/tools/pim/plugins}"
  mkdir -p "$TF_PLUGIN_CACHE_DIR"
}

_tofu() { mise x "$TOFU_PIN" -- tofu "$@"; }

@test "pim validate: every blueprint of this source passes" {
  command -v pim >/dev/null || skip "no pim on PATH"
  local d
  for d in "$SRC"/blueprints/*/; do
    [[ -f "${d}blueprint.yml" ]] || continue
    run pim validate "$d"
    [ "$status" -eq 0 ] || { echo "$d: $output"; return 1; }
  done
}

@test "every implementation: tofu init and tofu validate pass, and its tofu test suite" {
  command -v mise >/dev/null || skip "no mise: the pinned OpenTofu runs through it"
  local d n=0
  for d in "$SRC"/blueprints/*/*/; do
    compgen -G "$d*.tf" >/dev/null || continue
    rm -rf "$T/v" && mkdir -p "$T/v" && cp "$d"*.tf "$T/v/"
    [[ ! -d "${d}tests" ]] || cp -R "${d}tests" "$T/v/"
    run _tofu -chdir="$T/v" init -backend=false -input=false -no-color
    [ "$status" -eq 0 ] || { echo "$d: $output"; return 1; }
    run _tofu -chdir="$T/v" validate -no-color
    [ "$status" -eq 0 ] || { echo "$d: $output"; return 1; }
    # every implementation here carries its contract's suite, on the mock provider
    [[ -d "$T/v/tests" ]] || { echo "$d: no tests/"; return 1; }
    run _tofu -chdir="$T/v" test -no-color
    [ "$status" -eq 0 ] || { echo "$d: $output"; return 1; }
    n=$((n + 1))
  done
  [ "$n" -ge 1 ]
}
