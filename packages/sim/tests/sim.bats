#!/usr/bin/env bats
# sim: the declarations, list and show, validate, and login's two paths (your browser here; the
# address printed and the callback pasted back), run as a person runs them, in a temp HOME with
# every XDG directory inside it. Offline: the CLI that signs in is a fake (tests/fake-cli.py) that
# listens on 127.0.0.1 and asks for its page to be opened; the browser is a stub that follows the
# page's redirect_uri. The declarations are the declared cache core's declared.sh reads (a test's
# home has no ppm tracker: it is read as it is). anfs's libraries: ANFS_TEST_LIB's, else
# ANFS_LIB's, else the installed anfs's.
#   bats packages/sim/tests </dev/null

bats_require_minimum_version 1.5.0
unset ANFS_JOB _ANFS_JOB_SAID  # a person's ANFS_JOB never reaches a test (lib/anfs/job.sh)

setup() {
  PKG="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TOOL="$PKG/home/.local/bin/sim"
  local lib="${ANFS_TEST_LIB:-${ANFS_LIB:-}}" a
  if [[ -z "$lib" ]] && a=$(command -v anfs); then
    a=$(cd -P "${a%/*}" && pwd -P)/${a##*/}
    while [[ ! -d "${a%/*/*}/lib/anfs" && -L "$a" ]]; do
      a=$(cd -P "${a%/*}" && cd -P "$(dirname "$(readlink "$a")")" && pwd -P)/$(basename "$(readlink "$a")")
    done
    lib="${a%/*/*}/lib/anfs"
  fi
  [[ -f "$lib/bash.sh" && -f "$lib/declared.sh" ]] || skip "anfs's libraries are not at ${lib:-(no anfs)}"
  # the fake CLI's Python, found before HOME moves (a version manager's shim may need the person's)
  PY=$(python3 -c 'import sys; print(sys.executable)' 2>/dev/null) && [[ -x "$PY" ]] || skip "the fake CLI needs python3"
  lib=$(cd -P "$lib" && pwd -P)
  T=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  mkdir -p "$T/home/.config/anfs/tools/sim" "$T/bin" "$T/fake" "$T/tmp" "$T/log"
  ln -s "$PKG/home/.config/anfs/tools/sim/sim.env" "$T/home/.config/anfs/tools/sim/sim.env"
  # nothing of the caller's: its settings, its directories, its colour, its SSH session, its desktop
  unset $(for _p in ${_ANFS_TEST_UNSET:-}; do compgen -v "$_p"; done) "${!ANFS_SIM_@}" "${!ANFS_@}" \
    NO_COLOR CLICOLOR CLICOLOR_FORCE FORCE_COLOR SSH_CONNECTION SSH_CLIENT SSH_TTY DISPLAY WAYLAND_DISPLAY BROWSER
  export HOME="$T/home" TMPDIR="$T/tmp"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
  export XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
  export XDG_RUNTIME_DIR="$T/run"
  export ANFS_LIB="$lib" ANFS_LOG=off ANFS_EVENT_LOG=off COLUMNS=80
  export PY FAKE_HOME="$T/fake" LOG="$T/log" FAKE_CODE="C0DE-$RANDOM-not-real" FAKE_STATE="st-$RANDOM"
  # the fake CLI, and a browser that follows the page's redirect_uri with the fake's code
  printf '#!/usr/bin/env bash\nexec %q %q "$@"\n' "$PY" "$BATS_TEST_DIRNAME/fake-cli.py" > "$T/bin/fake-cli"
  cat > "$T/bin/browser-stub" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "$LOG/opened"
[[ -z "${STUB_BROWSER_IDLE:-}" ]] || exit 0
redirect=$("$PY" -c 'import sys, urllib.parse; q = urllib.parse.parse_qs(urllib.parse.urlparse(sys.argv[1]).query); print(q.get("redirect_uri", [""])[0])' "${*: -1}")
[[ "$redirect" == http://localhost:* ]] || exit 0
curl --silent --noproxy '*' --output /dev/null "${redirect}?code=$FAKE_CODE&state=$FAKE_STATE" &
EOF
  chmod +x "$T/bin/fake-cli" "$T/bin/browser-stub"
  export PATH="$T/bin:$PATH" ANFS_SIM_OPENER=browser-stub ANFS_SIM_TIMEOUT=20
  DECLARED="$XDG_STATE_HOME/anfs/declared/signin"
  mkdir -p "${DECLARED%/*}"
  : > "$DECLARED"
}

# A package <org>/<name> declaring the sign-ins of the YAML <meta.signin>
declare_pkg() {
  printf '%s\t%s\t%s\n' "$1" "$T/pkgs/${1#*/}" "$(yq -o json -I0 '.' <<< "$2")" >> "$DECLARED"
}

# The fake as a loopback sign-in (more fields after)
fake() {
  declare_pkg roteoh/fake "fake:
  title: The fake CLI
  run: [fake-cli, login]
  flow: loopback
  hosts: [accounts.example.test]
  account: [fake-cli, whoami]
$(sed 's/^/  /' <<< "$*")"
}

# A free port on 127.0.0.1
free_port() { "$PY" -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])'; }

widest() { local l w=0; while IFS= read -r l; do (( ${#l} <= w )) || w=${#l}; done <<< "$output"; echo "$w"; }

@test "help: bare, -h and --help differ, within their sizes and 80 columns; the flows topic" {
  run "$TOOL"
  [ "$status" -eq 0 ]
  local bare="$output"
  (( ${#lines[@]} <= 15 ))
  (( $(widest) <= 80 ))
  run "$TOOL" -h
  [ "$status" -eq 0 ]
  local short="$output"
  (( ${#lines[@]} <= 40 ))
  run "$TOOL" --help
  [ "$status" -eq 0 ]
  (( ${#lines[@]} <= 80 ))
  (( $(widest) <= 80 ))
  [ "$bare" != "$short" ]
  [ "$short" != "$output" ]
  run "$TOOL" help flows
  [ "$status" -eq 0 ]
  [[ "$output" == *loopback*paste*device*bootstrap* ]]
  (( $(widest) <= 80 ))
}

@test "list: nothing declared is an empty list; [] in JSON" {
  run "$TOOL" list
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run "$TOOL" list --json
  [ "$output" = "[]" ]
}

@test "list: each declared sign-in and its status: signed-out, signed-in, missing, unknown" {
  fake
  declare_pkg roteoh/other "gone:
  run: [no-such-cli, login]
  flow: device
  hosts: [github.com]
blind:
  run: [fake-cli, login]
  flow: paste
  hosts: [accounts.example.test]"
  run "$TOOL" list
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = $'fake\tsigned-out\tloopback\troteoh/fake\tThe fake CLI' ]
  [ "${lines[1]}" = $'gone\tmissing\tdevice\troteoh/other\t-' ]
  [ "${lines[2]}" = $'blind\tunknown\tpaste\troteoh/other\t-' ]
  echo loopback > "$FAKE_HOME/signed-in"
  run "$TOOL" list --json
  [ "$(yq -p json -r '.[0].status' <<< "$output")" = signed-in ]
  [ "$(yq -p json -r '.[0].account' <<< "$output")" = person@example.test ]
  [ "$(yq -p json -r '.[0].hosts[0]' <<< "$output")" = accounts.example.test ]
  [ "$(yq -p json -r '.[0].run' <<< "$output")" = "fake-cli login" ]
  _ANFS_TABLE=aligned _ANFS_TABLE_WIDTH=80 run "$TOOL" list
  [[ "${lines[0]}" == TOOL*STATUS*TYPE*PACKAGE*TITLE ]]
  (( $(widest) <= 80 ))
}

@test "show: one sign-in, its JSON the list's keys; one not declared is 69 with next:" {
  fake "headless: {run: [fake-cli, paste], flow: paste}"
  run "$TOOL" show fake
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "Name: fake" ]
  [ "${lines[1]}" = "Status: signed-out" ]
  [[ "$output" == *"Hosts:"*"  - accounts.example.test"* ]]
  [[ "$output" == *"Headless run: fake-cli paste"* ]]
  run "$TOOL" show fake --json
  local show
  show=$(yq -p json -o json -I0 '.' <<< "$output")
  run "$TOOL" list --json
  [ "$(yq -p json -o json -I0 '.[0]' <<< "$output")" = "$show" ]
  run "$TOOL" show nope
  [ "$status" -eq 69 ]
  [ "${lines[0]}" = "sim: no sign-in 'nope' is declared (an installed package's meta.signin)" ]
  [ "${lines[1]}" = "next: sim list" ]
}

@test "validate: a good declaration passes; a bad flow, url, hosts, run, and a name twice fail" {
  fake
  run "$TOOL" validate --json
  [ "$status" -eq 0 ]
  [ "$(yq -p json -r '[.[] | select(.status == "fail")] | length' <<< "$output")" = 0 ]
  declare_pkg roteoh/bad "worse:
  run: fake-cli
  flow: carrier-pigeon
  url: telepathy
  hosts: [https://accounts.example.test/]
  check: []
fake:
  run: [fake-cli, login]
  flow: loopback
  hosts: [accounts.example.test]"
  run "$TOOL" validate --json
  [ "$status" -eq 1 ]
  local fails
  fails=$(yq -p json -r '.[] | select(.status == "fail") | .thing + " " + .rule' <<< "$output")
  [[ "$fails" == *"worse run"* ]]
  [[ "$fails" == *"worse flow"* ]]
  [[ "$fails" == *"worse url"* ]]
  [[ "$fails" == *"worse hosts"* ]]
  [[ "$fails" == *"worse check"* ]]
  [[ "$fails" == *"fake name"* ]]
  # a package's directory, as a path: its package.yml's meta.signin
  mkdir -p "$T/pkgs/nohosts"
  printf 'meta:\n  signin:\n    nh: {run: [x], flow: device}\n' > "$T/pkgs/nohosts/package.yml"
  run "$TOOL" validate "$T/pkgs/nohosts" --json
  [ "$status" -eq 1 ]
  [ "$(yq -p json -r '.[] | select(.status == "fail") | .rule' <<< "$output")" = hosts ]
}

@test "validate: the declarations of gcloud, gam and gwscli pass" {
  local p
  for p in gcloud gam gwscli; do
    run "$TOOL" validate "$PKG/../$p" --json
    [ "$status" -eq 0 ] || { echo "$p: $output"; false; }
    [ "$(yq -p json -r '[.[] | select(.rule == "run" and .status == "ok")] | length' <<< "$output")" -ge 1 ]
  done
}

@test "login -n: the plan, the path and the command; nothing runs" {
  fake
  ANFS_SIM_PATH=local run "$TOOL" login fake -n -- --extra
  [ "$status" -eq 0 ]
  [[ "$output" == *"fake"*run*plan*"loopback, in your browser here: fake-cli login --extra"* ]]
  [ ! -e "$FAKE_HOME/got" ]
  ANFS_SIM_PATH=print run "$TOOL" login fake -n
  [[ "$output" == *"the address printed for any browser"* ]]
}

@test "login, local: the page opens in the browser, the callback reaches the CLI, signed in" {
  fake
  ANFS_SIM_PATH=local run "$TOOL" login fake -- --extra
  [ "$status" -eq 0 ]
  [ "$(cat "$FAKE_HOME/signed-in")" = loopback ]
  [ "$(cat "$FAKE_HOME/got")" = "args:--extra" ]
  [[ "$(cat "$LOG/opened")" == https://accounts.example.test/o/auth\?* ]]
  [[ "$output" == *fake*run*done*"signed in as person@example.test"* ]]
  # the run's directory is gone
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "login, auto: no SSH and a desktop is local; an SSH session prints" {
  fake
  if [[ "$OSTYPE" != darwin* ]]; then export DISPLAY=:0; fi
  run -0 "$TOOL" login fake -n
  [[ "$output" == *"in your browser here"* ]]
  SSH_CONNECTION="192.0.2.1 50000 192.0.2.2 22" run -0 "$TOOL" login fake -n
  [[ "$output" == *"the address printed"* ]]
  # no opener: printed too
  ANFS_SIM_OPENER=no-such-opener run -0 "$TOOL" login fake -n
  [[ "$output" == *"the address printed"* ]]
}

@test "login, print: the address printed, the pasted callback delivered to the port; nothing kept" {
  fake
  export FAKE_PORT
  FAKE_PORT=$(free_port)
  ANFS_LOG= _ANFS_TEST_TERMINAL=1 ANFS_SIM_PATH=print run "$TOOL" login fake \
    <<< "http://localhost:$FAKE_PORT/?state=$FAKE_STATE&code=$FAKE_CODE&scope=x"
  [ "$status" -eq 0 ]
  [ "$(cat "$FAKE_HOME/signed-in")" = loopback ]
  [[ "$output" == *"https://accounts.example.test/o/auth?"*"redirect_uri=http%3A%2F%2Flocalhost%3A$FAKE_PORT%2F"* ]]
  [[ "$output" == *"handed to fake-cli on port $FAKE_PORT"* ]]
  [[ "$output" == *"signed in as person@example.test"* ]]
  [ ! -e "$LOG/opened" ]
  # the code is nowhere: not in the output, the log, HOME or TMPDIR
  [[ "$output" != *"$FAKE_CODE"* ]]
  run grep -rl -- "$FAKE_CODE" "$HOME" "$TMPDIR"
  [ "$status" -eq 1 ]
  [ -f "$XDG_STATE_HOME/anfs/anfs.log" ]
}

@test "login, print: a wrong port, another state, a page elsewhere are refused and asked again" {
  fake
  export FAKE_PORT
  FAKE_PORT=$(free_port)
  ANFS_SIM_PATH=print _ANFS_TEST_TERMINAL=1 run "$TOOL" login fake < <(
    printf '%s\n' "http://localhost:1/?state=$FAKE_STATE&code=$FAKE_CODE" \
      "http://localhost:$FAKE_PORT/?state=other&code=$FAKE_CODE" \
      "http://localhost:$FAKE_PORT/?state=$FAKE_STATE&code=$FAKE_CODE")
  [ "$status" -eq 0 ]
  [[ "$output" == *"that is port 1; the sign-in waits on $FAKE_PORT"* ]]
  [[ "$output" == *"its state differs"* ]]
  [ "$(cat "$FAKE_HOME/signed-in")" = loopback ]
  # three wrong ones: it gives up, the CLI is stopped, the run's directory gone
  rm -f "$FAKE_HOME/signed-in"
  FAKE_PORT=$(free_port)
  ANFS_SIM_PATH=print _ANFS_TEST_TERMINAL=1 run "$TOOL" login fake < <(
    printf '%s\n' "https://evil.example.test/?code=x" "file:///etc/passwd" "http://localhost:1/")
  [ "$status" -eq 1 ]
  [[ "$output" == *"no address fake-cli took, after 3 tries"* ]]
  [ ! -e "$FAKE_HOME/signed-in" ]
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "login: a page on a host the declaration does not name is refused, never opened" {
  fake
  FAKE_HOST=evil.example.test FAKE_EXIT_AFTER_OPEN=1 ANFS_SIM_PATH=local run "$TOOL" login fake
  [ "$status" -eq 3 ]
  [[ "$output" == *"refused to open what fake-cli asked for: evil.example.test is not one of the sign-in's hosts"* ]]
  [ ! -e "$LOG/opened" ]
  [[ "$output" == *fake*run*failed*"fake-cli exited 3"* ]]
}

@test "login, url: output: the address read from what the CLI prints" {
  fake "url: output"
  FAKE_PRINT=1 ANFS_SIM_PATH=local run "$TOOL" login fake
  [ "$status" -eq 0 ]
  [ "$(cat "$FAKE_HOME/signed-in")" = loopback ]
  [[ "$(cat "$LOG/opened")" == https://accounts.example.test/o/auth\?* ]]
}

@test "login, print with headless: its own run and flow; the CLI asks for the code itself" {
  fake "headless: {run: [fake-cli, paste], flow: paste}"
  ANFS_SIM_PATH=print run "$TOOL" login fake <<< "$FAKE_CODE"
  [ "$status" -eq 0 ]
  [ "$(cat "$FAKE_HOME/signed-in")" = paste ]
  [[ "$output" == *"open this address in a browser"* ]]
  [[ "$output" == *"https://accounts.example.test/o/auth?"* ]]
}

@test "login: the check says not signed in after the CLI ends: 1; a bootstrap flow and a CLI missing" {
  declare_pkg roteoh/fake "fake:
  run: [fake-cli, paste]
  flow: paste
  hosts: [accounts.example.test]
  check: ['false']
boot:
  run: [fake-cli, login]
  flow: bootstrap
  hosts: [accounts.example.test]
gone:
  run: [no-such-cli]
  flow: device
  hosts: [github.com]"
  STUB_BROWSER_IDLE=1 ANFS_SIM_PATH=local run "$TOOL" login fake <<< "$FAKE_CODE"
  [ "$status" -eq 1 ]
  [[ "$output" == *"its check says it is not signed in"* ]]
  [[ "$output" == *"next: sim show fake"* ]]
  run "$TOOL" login boot
  [ "$status" -eq 69 ]
  [[ "$output" == *"needs the back channel"* ]]
  run "$TOOL" login gone
  [ "$status" -eq 69 ]
  [[ "$output" == *"no-such-cli is not on PATH"* ]]
}

@test "login, print, loopback: no terminal to paste into is 77, before anything runs" {
  fake
  ANFS_SIM_PATH=print run "$TOOL" login fake </dev/null
  [ "$status" -eq 77 ]
  [ ! -e "$FAKE_HOME/got" ]
}

@test "login: the CLI stopped when the sign-in takes longer than ANFS_SIM_TIMEOUT" {
  fake
  STUB_BROWSER_IDLE=1 ANFS_SIM_TIMEOUT=2 ANFS_SIM_PATH=local run "$TOOL" login fake
  [ "$status" -eq 1 ]
  [[ "$output" == *"not signed in after 2s"* ]]
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "the browser stand-in: outside a sign-in, or given no http(s) address, it refuses" {
  local b="$PKG/home/.local/lib/anfs/tools/sim/browser"
  run "$b" https://accounts.example.test/
  [ "$status" -eq 1 ]
  [[ "$output" == *"no sign-in is running here"* ]]
  mkdir -m 700 "$T/run1"; : > "$T/run1/urls"
  _SIM_RUN="$T/run1" run "$b" "javascript:alert(1)"
  [ "$status" -eq 1 ]
  _SIM_RUN="$T/run1" run "$b" -a Safari https://accounts.example.test/x
  [ "$status" -eq 0 ]
  [ "$(cat "$T/run1/urls")" = https://accounts.example.test/x ]
}

@test "settings: config list shows each" {
  unset ANFS_SIM_TIMEOUT
  run "$TOOL" config list
  [ "$status" -eq 0 ]
  [[ "$output" == *ANFS_SIM_PATH*auto* ]]
  [[ "$output" == *ANFS_SIM_TIMEOUT*600* ]]
}
