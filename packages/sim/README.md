# sim

The sign-in manager: one sign-in flow for every CLI that signs in by URL (gcloud, GAM, gwscli,
and any other that opens a browser to sign in). A CLI's package declares its sign-in once; `sim
login <name>` runs it and takes the browser's part, the same way for every CLI, so nobody does
gcloud's, GAM's or gwscli's browser dance by hand. The design, and what comes next (the back
channel over SSH, the offer to anfs's core): roteoh's item inlet (rote-bgx8).

## Layout

| Path | Purpose |
|------|---------|
| `~/.local/bin/sim` | the tool (`sim -h`, `sim help flows`) |
| `~/.local/lib/anfs/tools/sim/browser` | the browser stand-in a sign-in runs with (BROWSER, open, xdg-open) |
| `~/.config/anfs/tools/sim/sim.env` | its settings: `ANFS_SIM_PATH`, `ANFS_SIM_OPENER`, `ANFS_SIM_TIMEOUT` |
| `~/.config/sh/20-tools/sim.sh` | its completion |

## Using it

```sh
sim list                                  # the sign-ins the installed packages declare, signed in or not
sim show gcloud
sim login gcloud                          # gcloud auth login, the page in your browser
sim login gcloud-adc                      # Application Default Credentials (OpenTofu's google provider)
sim login gwscli -- --bundle=readonly     # what follows -- goes to the CLI
sim login gam -n                          # the plan: the path and the command; nothing runs
```

## The two paths

- **Here** (a desktop, no SSH session): sim opens the sign-in page in your browser, and the CLI's
  loopback callback reaches it unaided.
- **Printed** (an SSH session, or no desktop): sim prints the page's address; open it in any
  browser, on any machine, and sign in. For a loopback sign-in the browser then fails to load a
  page on `http://localhost:<port>` (nothing listens there on your machine): copy that address
  from the address bar and paste it at sim's prompt. sim checks it (localhost, the port the CLI
  waits on, the same `state`) and hands it to the CLI on this machine. A paste or device sign-in
  asks for its code itself.

`ANFS_SIM_PATH=local|print` chooses one (`sim config set ANFS_SIM_PATH=print`).

## Declaring a sign-in

In the CLI's package.yml (see `sim help flows`):

```yaml
meta:
  signin:
    gcloud:
      title: Google Cloud CLI, as you
      run: [gcloud, auth, login]          # the login command, an argv
      flow: loopback                      # loopback | paste | device | bootstrap
      url: browser                        # it opens the page (BROWSER, open, xdg-open) | output: it prints it
      hosts: [accounts.google.com]        # the only hosts sim opens or prints
      account: [gcloud, auth, list, --filter=status:ACTIVE, "--format=value(account)"]   # who; or check: exit 0
      headless: {run: [gcloud, auth, login, --no-launch-browser], flow: paste}         # when printed
```

Installing the package registers it (sim reads `ppm list --meta signin` through core's
declared.sh); `sim validate` checks every declaration, or a package's: `sim validate
packages/gcloud`.

## What it keeps safe

- It opens or prints only `https` pages (or the CLI's own page on localhost) on the declaration's
  `hosts`, and only what the login command you ran asked for: the stand-in exists only in that
  command's environment and writes only to its run's private directory (0700, removed at exit).
- The pasted address holds the sign-in's code: read hidden, checked, handed to curl on its stdin
  (never an argv, a file or the log), no proxy, no redirect followed. Three wrong ones and sim
  stops the CLI.
- A check's output is never shown (it may be a token). What a CLI keeps after signing in
  (gcloud's refresh token in `~/.config/gcloud`) is the CLI's, unchanged.
- `sim login` is `--grant terminal` (the toolkit API never runs it) and `--host` (refused in a
  job's sandbox).

## Exit codes

The CLI's own; 1 when its check says it is not signed in, or no pasted address was taken, or it
took longer than `ANFS_SIM_TIMEOUT`; 69 a sign-in not declared or its command missing; 77 no
terminal to paste into; 78 a declaration or setting that is wrong (`sim validate`).

## Tests

`bats packages/sim/tests </dev/null`: offline. The CLI is a fake (`tests/fake-cli.py`, Python 3)
that listens on 127.0.0.1 and asks for its page to be opened; the browser a stub that follows the
page's `redirect_uri`.
