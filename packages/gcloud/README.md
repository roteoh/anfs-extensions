# gcloud

The [Google Cloud CLI](https://cloud.google.com/cli/), installed by mise and pinned. In
roteoh's Google Workspace work it is the login OpenTofu's `google` provider uses when pim plans
and applies a Google target (Application Default Credentials), and the command-line half of the
console steps (checking a project, its APIs and IAM).

## Layout

| Path | Purpose |
|------|---------|
| `~/.config/mise/conf.d/gcloud.toml` | mise tool config: `gcloud`, pinned (jdx/vfox-gcloud) |
| `~/.config/gcloud/` | gcloud's own config and credentials (gcloud's, not this package's) |

## After installing

```sh
gcloud auth login                       # gcloud's own commands, as you
gcloud auth application-default login   # the login OpenTofu's google provider uses
```

Both open a browser. With roteoh/sim installed, `sim login gcloud` and `sim login gcloud-adc`
run them the standard way, here or over SSH (the address printed, the callback pasted back): this
package declares both (package.yml's `meta.signin`). They keep a **refresh token on disk** in `~/.config/gcloud/`
(`application_default_credentials.json` for the second), readable by anything running as you.
That is gcloud's design, not a choice here; revoke with `gcloud auth revoke` and
`gcloud auth application-default revoke`. A short-lived token minted per run would avoid it: a
request to anfs for pim (roteoh's summit, rote-u16z).

Usage reporting is off unless you opt in (`gcloud config get disable_usage_reporting`).

## Upgrading

The version is pinned in the toml: change it there (`mise ls-remote gcloud` lists them), then
`ppm upgrade`. `gcloud components update` does not apply to a mise install.

## Linux

mise downloads Google's archive. On Linux gcloud needs a Python 3 on PATH (macOS's archive
bundles one); anfs/python, or the distro's `python3`.

## Tests

`bats packages/gcloud/tests </dev/null`: offline, nothing installed.
