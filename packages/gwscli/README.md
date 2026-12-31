# gwscli

[gwscli](https://developers.google.com/workspace/guides/workspace-cli), Google's official
Workspace CLI (Drive, Docs, Sheets, Gmail, Calendar, Chat, Slides, Tasks, People), installed by
mise and pinned; and **gwscli-as**, which runs it as one of your Google accounts with an access
token minted for each call from a refresh token in 1Password, so no Google credential sits on
disk. Workspace and personal Google accounts work alike. (Not `gws`, googleworkspace/cli: that is
the earlier community CLI, frozen at 0.22.5.)

## Layout

| Path | Purpose |
|------|---------|
| `~/.config/mise/conf.d/gwscli.toml` | mise tool config: `http:gwscli`, a pinned checksum and size per platform; telemetry off |
| `~/.local/bin/gwscli-as` | the token wrapper (an anfs tool: `gwscli-as -h`) |
| `~/.config/anfs/tools/gwscli-as/accounts.yml` | the account map: which 1Password item holds each account (copied once, then yours) |
| `~/.config/anfs/tools/gwscli-as/gwscli-as.env` | its settings: `ANFS_GWSCLI_AS_ACCOUNT` (the default account), `ANFS_GWSCLI_AS_ACCOUNTS` (the map's path) |
| `~/.config/sh/20-tools/gwscli-as.sh` | its completion |

## How it is installed, and pinned

Google serves gwscli from `dl.google.com/workspace-cli/<platform>/gwscli` (`macos_silicon`,
`linux`, `linux_arm64`): one unversioned URL per platform, always the latest build. There are no
versioned URLs, no GitHub releases and no published checksums (Google's own npm launcher says so:
"dl.google.com doesn't publish checksums for it"). So the toml's version is a label
(`gwscli version`'s), and the pin is the sha256 and size per platform, taken when the version was
pinned: mise refuses a binary that differs. When Google ships a new build, a fresh install fails
on the checksum until the pin is bumped; one already installed keeps working. The macOS binary is
signed by Google (team `EQHXZ8M8AV`).

Telemetry is on by default in gwscli. The toml's `[env]` sets `GWSCLI_TELEMETRY_ENABLED=0` for
every gwscli mise runs (a shim, `mise exec`, an activated shell), and gwscli-as sets it too. For
the setting in gwscli's own config as well: `gwscli logging off` (`gwscli logging status`).

## Upgrading

1. Download each platform's binary into a scratch directory and hash it (`shasum -a 256`, `wc -c`);
   run the macOS one's `gwscli version` (with `GWSCLI_TELEMETRY_ENABLED=0`).
2. Put the version, the three checksums and sizes in `gwscli.toml`; bump `package.yml`'s version at
   the release.
3. `ppm upgrade roteoh/gwscli`, then check the agent skills against the new build before using
   them: `gwscli skills install --dir <scratch dir>` and diff it with yours.

## Accounts

An account is three values in 1Password: the OAuth client's `client_id` and `client_secret`, and
the account's `refresh_token`. One item per account, its fields named so, is the short form.

1. **The client.** A Workspace account uses its organisation's Desktop OAuth client (Internal
   audience, "Use this client for an AI-powered agent" ticked). A personal Google account has its
   own: Google Cloud's [personal mode setup](https://console.cloud.google.com/auth/overview/personal?apis=ws,wsmcp,tasksmcp&clientType=desktop&isAgent=true)
   makes the project, enables the APIs and picks Desktop and agent. Download `client_secret.json`.
2. **The consent, once** (a browser, at your terminal; never in a script):

   ```sh
   gwscli auth setup --oauth_client_file=client_secret.json   # logs out first: it asks
   gwscli auth login --bundle=readonly                        # or the apps and commands you need
   ```

   Or `sim login gwscli -- --bundle=readonly` (roteoh/sim), the same here or over SSH.

3. **Into 1Password.** gwscli keeps what it was given in `token.json` and
   `client_credentials.json`, in `~/Library/Application Support/gwscli/` (macOS) or
   `~/.config/gwscli/` (Linux). Put `client_id` and `client_secret` (from `client_secret.json`'s
   `installed`) and `refresh_token` (from `token.json`) in the account's 1Password item.
4. **Delete the local copies**: `rm` the two files and `client_secret.json`. Not `gwscli auth
   logout` or `reset`: they revoke the refresh token you just stored.
5. **Map it**, in `~/.config/anfs/tools/gwscli-as/accounts.yml`:

   ```yaml
   accounts:
     work:
       item: op://<vault>/<item>        # fields client_id, client_secret, refresh_token
     personal-1:
       client_id: op://<vault>/<item>/client_id
       client_secret: op://<vault>/<item>/client_secret
       refresh_token: op://<vault>/<item>/refresh_token
       op_account: <1password account>  # only when op has more than one account signed in
   ```

   `gwscli-as list` and `gwscli-as show <account>` check it (they read no secret);
   `gwscli-as config set ANFS_GWSCLI_AS_ACCOUNT=work` makes one the default.

A refresh token from an Internal client does not expire by time (it ends on a revoke, a password
change with Gmail scopes, six months unused, or a new scope). One from an External client in
testing status lasts 7 days: a personal account's client should be published to production, or
signed in again weekly. When Google refuses the refresh token, gwscli-as says so (exit 77): sign
in again (steps 2 to 4).

## Using it

```sh
gwscli-as run --account work drive list_recent_files
gwscli-as run -a personal-1 -- gmail search_threads --help    # -- before gwscli's own -h/--help
ANFS_GWSCLI_AS_ACCOUNT=work gwscli-as run sheets read_values ...
```

Each call reads the three values (`op read`: Touch ID, or the 1Password session), trades them at
`https://oauth2.googleapis.com/token` for an access token (about an hour), and execs gwscli with it
in `GWSCLI_OAUTH_TOKEN`, which gwscli keeps in memory only. Nothing is written to disk or logged:
the values stay in gwscli-as's variables and pipes (curl gets the form on its stdin, never in its
argv), and only the access token reaches gwscli. A token is minted per call, never cached (a cache
would be a file or a daemon).

### Other commands

`gwscli-as exec` runs any command with the token in `GWSCLI_OAUTH_TOKEN` and
`GOOGLE_WORKSPACE_CLI_TOKEN` (the variable `gws` reads):

```sh
gwscli-as exec -a work -- gws drive files list
gwscli-as exec -a work -- bash -c \
  'curl -sS -H @<(printf "Authorization: Bearer %s" "$GWSCLI_OAUTH_TOKEN") \
     "https://www.googleapis.com/drive/v3/about?fields=user"'
```

curl takes the header from a pipe (`-H @<(...)`), so the token is not in its argv.

### Exit codes

64 usage (no account given and no default), 69 a command missing (op, curl, gwscli), 75 Google's
token endpoint unreachable, 77 a credential refused (1Password, or Google: `invalid_grant`,
`invalid_client`), 78 the account map is wrong; otherwise gwscli's own.

## What it needs

`op` (1Password's CLI: anfs/1password, a higher layer than this package, so not a declared
dependency), `curl`, and `yq` (anfs's base).

## Tests

`bats packages/gwscli/tests </dev/null`: offline, with no credential; op, curl and gwscli are stubs.
`anfs tool validate packages/gwscli` checks gwscli-as against anfs's standard.
