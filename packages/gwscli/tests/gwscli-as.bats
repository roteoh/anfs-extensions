#!/usr/bin/env bats
# gwscli-as: the account map, the token minted per call, and nothing written or shown. Offline and
# with no credential: op, curl and gwscli are stubs on PATH (op hands out fake values, curl checks
# what it is sent and answers as Google's token endpoint does, gwscli prints what it was given).
# A temp HOME with every XDG directory inside it; anfs's libraries as the gwscli-as tool finds
# them (ANFS_TEST_LIB, else ANFS_LIB, else the installed anfs's).
#
#   bats packages/gwscli/tests </dev/null

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)

CID=cid-0123.apps.googleusercontent.com
SECRET='GOCSPX-se"cr\et'          # a quote and a backslash: curl's config must carry both
REFRESH='1//0g-REFRESH-not-real'
TOKEN=ya29.ACCESS-not-real

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TOOL="$PKG/home/.local/bin/gwscli-as"
  local lib="${ANFS_TEST_LIB:-${ANFS_LIB:-}}" a
  if [[ -z "$lib" ]] && a=$(command -v anfs); then
    a=$(cd -P "${a%/*}" && pwd -P)/${a##*/}
    while [[ ! -d "${a%/*/*}/lib/anfs" && -L "$a" ]]; do
      a=$(cd -P "${a%/*}" && cd -P "$(dirname "$(readlink "$a")")" && pwd -P)/$(basename "$(readlink "$a")")
    done
    lib="${a%/*/*}/lib/anfs"
  fi
  [[ -f "$lib/bash.sh" && -f "$lib/table.sh" ]] || skip "anfs's libraries are not at ${lib:-(no anfs)}"
  lib=$(cd -P "$lib" && pwd -P)
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  CONF="$T/home/.config/anfs/tools/gwscli-as"
  mkdir -p "$CONF" "$T/bin" "$T/log" "$T/tmp"
  ln -s "$PKG/home/.config/anfs/tools/gwscli-as/gwscli-as.env" "$CONF/gwscli-as.env"
  # nothing of the caller's: its settings, its directories, its colour, its token
  unset "${!ANFS_GWSCLI_AS_@}" "${!ANFS_@}" "${!GWSCLI_@}" GOOGLE_WORKSPACE_CLI_TOKEN NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR
  export HOME="$T/home" TMPDIR="$T/tmp"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export XDG_RUNTIME_DIR="$T/run"
  export ANFS_LIB="$lib" ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80
  # the fake values reach the stubs by files, never the environment gwscli-as passes on
  export LOG="$T/log"
  printf '%s' "$CID" > "$LOG/client_id"; printf '%s' "$SECRET" > "$LOG/client_secret"
  printf '%s' "$REFRESH" > "$LOG/refresh_token"; printf '%s' "$TOKEN" > "$LOG/token"
  stubs
  export PATH="$T/bin:$PATH"
  map
}

# The stubs. Each writes its argv (and curl its stdin) under $LOG, outside HOME and TMPDIR
stubs() {
  cat > "$T/bin/op" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "$LOG/op.argv"
[[ -z "${STUB_OP_FAIL:-}" ]] || { echo '[ERROR] not signed in' >&2; exit 1; }
[[ "$1 $2" == "read --no-newline" ]] || exit 9
ref=${*: -1}
case "$ref" in
  */client_id|*/client_secret|*/refresh_token) cat "$LOG/${ref##*/}" ;;
  *) exit 1 ;;
esac
EOF
  cat > "$T/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "$LOG/curl.argv"
cat > "$LOG/curl.stdin"
[[ -z "${STUB_CURL_FAIL:-}" ]] || { echo 'curl: (6) Could not resolve host' >&2; exit 6; }
if [[ -n "${STUB_RESPONSE:-}" ]]; then printf '%s' "$STUB_RESPONSE"
else printf '{"access_token":"%s","expires_in":3599,"token_type":"Bearer"}' "$(cat "$LOG/token")"; fi
EOF
  cat > "$T/bin/gwscli" <<'EOF'
#!/usr/bin/env bash
printf 'args:%s\n' "$*"
printf 'token:%s\n' "${GWSCLI_OAUTH_TOKEN:-}"
printf 'gws:%s\n' "${GOOGLE_WORKSPACE_CLI_TOKEN:-}"
printf 'telemetry:%s\n' "${GWSCLI_TELEMETRY_ENABLED:-}"
env > "$LOG/gwscli.env"
EOF
  cat > "$T/bin/envdump" <<'EOF'
#!/usr/bin/env bash
printf 'args:%s\n' "$*"
printf 'token:%s\n' "${GWSCLI_OAUTH_TOKEN:-}"
printf 'gws:%s\n' "${GOOGLE_WORKSPACE_CLI_TOKEN:-}"
env > "$LOG/envdump.env"
EOF
  chmod +x "$T/bin/"*
}

map() {
  cat > "$CONF/accounts.yml" <<'EOF'
accounts:
  work:
    item: op://Work/gwscli-work
  personal-1:
    client_id: op://Private/gwscli-p1/client_id
    client_secret: op://Private/gwscli-p1/client_secret
    refresh_token: op://Private/gwscli-p1/refresh_token
    op_account: personal.example
EOF
}

# No secret in $1 (a file, or a directory searched whole)
clean() { ! grep -rqF -e "$SECRET" -e "$REFRESH" -e "$TOKEN" -e "$CID" "$1"; }

@test "help: the commands, within 80 columns; an unknown command is 64 with next:" {
  run "$TOOL"
  [ "$status" -eq 0 ]
  [[ "$output" == *run* && "$output" == *list* && "$output" == *show* ]]
  run "$TOOL" run --help
  [ "$status" -eq 0 ]
  [[ "$output" == *GWSCLI_OAUTH_TOKEN* ]]
  local l
  for l in "${lines[@]}"; do (( ${#l} <= 80 )); done
  run "$TOOL" frobnicate
  [ "$status" -eq 64 ]
  [ "${lines[-1]}" = "next: gwscli-as -h" ]
}

@test "run: gwscli gets the minted token, telemetry off, and its arguments, -- and all" {
  run "$TOOL" run --account work drive list_recent_files --pageSize 5
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "args:drive list_recent_files --pageSize 5" ]
  [ "${lines[1]}" = "token:$TOKEN" ]
  [ "${lines[2]}" = "gws:" ]
  [ "${lines[3]}" = "telemetry:0" ]
  run "$TOOL" run -a work -- drive search_files --help
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "args:drive search_files --help" ]
}

@test "run: item: is the three fields of one item; op_account: is op's --account" {
  run "$TOOL" run -a work drive x
  [ "$status" -eq 0 ]
  [ "$(grep -c '^op://Work/gwscli-work/\(client_id\|client_secret\|refresh_token\)$' "$LOG/op.argv")" -eq 3 ]
  run ! grep -qx -- --account "$LOG/op.argv"
  : > "$LOG/op.argv"
  run "$TOOL" run -a personal-1 drive x
  [ "$status" -eq 0 ]
  [ "$(grep -c -x personal.example "$LOG/op.argv")" -eq 3 ]
  grep -qx op://Private/gwscli-p1/refresh_token "$LOG/op.argv"
}

@test "run: the form goes to Google's endpoint on curl's stdin, quoted; no secret in an argv" {
  run "$TOOL" run -a work drive x
  [ "$status" -eq 0 ]
  grep -qx 'url = "https://oauth2.googleapis.com/token"' "$LOG/curl.stdin"
  grep -qx 'data-urlencode = "grant_type=refresh_token"' "$LOG/curl.stdin"
  grep -qxF "data-urlencode = \"client_id=$CID\"" "$LOG/curl.stdin"
  grep -qxF 'data-urlencode = "client_secret=GOCSPX-se\"cr\\et"' "$LOG/curl.stdin"
  grep -qxF "data-urlencode = \"refresh_token=$REFRESH\"" "$LOG/curl.stdin"
  grep -qx -- '--proto' "$LOG/curl.argv"
  grep -qx -- '--config' "$LOG/curl.argv"
  clean "$LOG/curl.argv"
  clean "$LOG/op.argv"
}

@test "run: only the access token reaches gwscli; nothing is written to HOME or TMPDIR" {
  local before after
  before=$(find "$HOME" "$TMPDIR" | sort)
  run "$TOOL" run -a work drive x
  [ "$status" -eq 0 ]
  after=$(find "$HOME" "$TMPDIR" | sort)
  [ "$before" = "$after" ]
  clean "$HOME"
  clean "$TMPDIR"
  grep -qx "GWSCLI_OAUTH_TOKEN=$TOKEN" "$LOG/gwscli.env"
  run ! grep -qF -e "$SECRET" -e "$REFRESH" -e "$CID" "$LOG/gwscli.env"
}

@test "run: the token is never printed by gwscli-as, on success or failure" {
  run "$TOOL" -v run -a work drive x
  [ "$status" -eq 0 ]
  [ "$(grep -cF "$TOKEN" <<< "$output")" -eq 1 ]   # the stub's own token: line, no other
  STUB_RESPONSE='{"error":"invalid_grant","error_description":"Token has been expired or revoked."}' \
    run "$TOOL" run -a work drive x
  [ "$status" -eq 77 ]
  [[ "$output" == *"Google refused the refresh token (Token has been expired or revoked.)"*"sign in again"* ]]
  [[ "$output" != *"$REFRESH"* && "$output" != *"$SECRET"* ]]
}

@test "exec: another command, the token in GWSCLI_OAUTH_TOKEN and GOOGLE_WORKSPACE_CLI_TOKEN" {
  run "$TOOL" exec -a work -- envdump files list --flag
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "args:files list --flag" ]
  [ "${lines[1]}" = "token:$TOKEN" ]
  [ "${lines[2]}" = "gws:$TOKEN" ]
  run ! grep -qF -e "$SECRET" -e "$REFRESH" "$LOG/envdump.env"
  run "$TOOL" exec -a work
  [ "$status" -eq 64 ]
}

@test "the default account: ANFS_GWSCLI_AS_ACCOUNT; none and no --account is 64 with next:" {
  run "$TOOL" run drive x
  [ "$status" -eq 64 ]
  [[ "$output" == *"which account?"* ]]
  [ "${lines[-1]}" = "next: gwscli-as list" ]
  ANFS_GWSCLI_AS_ACCOUNT=personal-1 run "$TOOL" run drive x
  [ "$status" -eq 0 ]
  grep -qx personal.example "$LOG/op.argv"
  run "$TOOL" config set ANFS_GWSCLI_AS_ACCOUNT=work
  [ "$status" -eq 0 ]
  run "$TOOL" list
  [ "${lines[0]}" = $'work\tyes\top://Work/gwscli-work' ]
}

@test "errors: no map, an unknown account, a bad reference, a bad name; none reads 1Password" {
  run "$TOOL" run -a nope drive x
  [ "$status" -eq 78 ]
  [[ "$output" == *"no account 'nope'"* ]]
  run "$TOOL" run -a 'x;rm' drive x
  [ "$status" -eq 64 ]
  printf 'accounts:\n  bad:\n    client_id: plain\n    client_secret: op://a/b/c\n    refresh_token: op://a/b/d\n' > "$CONF/accounts.yml"
  run "$TOOL" run -a bad drive x
  [ "$status" -eq 78 ]
  [[ "$output" == *"client_id is no op://"* ]]
  rm "$CONF/accounts.yml"
  run "$TOOL" run -a work drive x
  [ "$status" -eq 78 ]
  [[ "$output" == *"no account map at ~/.config/anfs/tools/gwscli-as/accounts.yml"* ]]
  [ ! -e "$LOG/op.argv" ]
  [ ! -e "$LOG/curl.argv" ]
}

@test "errors: 1Password refuses (77, no curl), Google unreachable (75), gwscli missing (69)" {
  STUB_OP_FAIL=1 run "$TOOL" run -a work drive x
  [ "$status" -eq 77 ]
  [[ "$output" == *"1Password gave no client_id for account 'work'"* ]]
  [ ! -e "$LOG/curl.argv" ]
  STUB_CURL_FAIL=1 run "$TOOL" run -a work drive x
  [ "$status" -eq 75 ]
  STUB_RESPONSE='{"error":"invalid_client","error_description":"The OAuth client was not found."}' \
    run "$TOOL" run -a work drive x
  [ "$status" -eq 77 ]
  [[ "$output" == *"invalid_client: The OAuth client was not found."* ]]
  rm "$T/bin/gwscli"
  PATH="$T/bin:/usr/bin:/bin:$(dirname "$(command -v yq)")" run "$TOOL" run -a work drive x
  [ "$status" -eq 69 ]
  [[ "$output" == *"gwscli is not on PATH"* ]]
}

@test "list and show: the references, never a value; nothing read from 1Password" {
  run "$TOOL" list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'work\t\top://Work/gwscli-work' ] || [ "${lines[0]}" = $'work\t-\top://Work/gwscli-work' ]
  [[ "${lines[1]}" == personal-1*fields ]]
  run "$TOOL" list --json
  [ "$(yq -p json -r '.[1].refresh_token' <<< "$output")" = op://Private/gwscli-p1/refresh_token ]
  [ "$(yq -p json -r '.[0].client_secret' <<< "$output")" = op://Work/gwscli-work/client_secret ]
  run "$TOOL" show personal-1
  [ "$status" -eq 0 ]
  [[ "$output" == *"Op account: personal.example"* ]]
  [[ "$output" == *"Refresh token: op://Private/gwscli-p1/refresh_token"* ]]
  [ ! -e "$LOG/op.argv" ]
}

@test "the shipped map: valid, empty, and list says so" {
  cp "$PKG/home/.config/anfs/tools/gwscli-as/accounts.yml" "$CONF/accounts.yml"
  run "$TOOL" list
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run "$TOOL" list --json
  [ "$output" = "[]" ]
}
