# anfs-extensions (roteoh)

roteoh's public anfs source: the packages it publishes (gam, for Google Workspace), for anyone to install. It is
`roteoh/anfs-extensions`, the standard name of an organisation's public package repository (talc,
anfs-xd0jk); roteoh's private `.anfs` holds the organisation itself (its spaces, its people), never
what is published here. Its resources are `roteoh/<name>` (an address names the organisation, never
the source), cloned at `~/.local/share/anfs/sources/roteoh/extensions`.

```
packages/<name>/     ppm: package.yml, home/ (linked into $HOME), install.sh, tests/
```

## Install

```sh
anfs source create roteoh/extensions anfs-extensions   # until anfs knows the name by itself
anfs source pull roteoh/extensions
ppm install roteoh/<name>
```

These packages build on anfs's own (`anfs/<name>`, from anfs-io's sources, which every machine
has): a dependency resolves in its dependent's organisation or a lower one, so a package here may
depend on anfs's, never the other way.

| Package | What it is |
| --- | --- |
| [gam](packages/gam/README.md) | GAM7, for Google Workspace administration |
| [gcloud](packages/gcloud/README.md) | The Google Cloud CLI, pinned: the login OpenTofu's google provider uses |
| [gwscli](packages/gwscli/README.md) | Google's Workspace CLI, pinned, and gwscli-as: it as any of your Google accounts, a token minted per call |
| [sim](packages/sim/README.md) | The sign-in manager: one sign-in flow for every CLI that signs in by URL (`sim login gcloud`) |
