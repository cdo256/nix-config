# Incus research workspaces

This guide describes how to create and maintain a research guest on Orville
using the `nix-dev-research-daemon-v2` image and the `research` Incus profile.

## 1. Enter the flake environment

From the mutix checkout on Orville:

```sh
cd /home/cdo/src/mutix
direnv allow
direnv reload
type -a incusdo
```

The first `incusdo` entry should be a `/nix/store/...` path. The repository's
`.envrc` uses the flake development shell, which provides the current
`python-utils` package.

When using `sudo`, preserve that selected executable explicitly:

```sh
sudo -E "$(command -v incusdo)" --help
```

## 2. Create a workspace

Choose a unique Incus instance name:

```sh
sudo incus launch nix-dev-research-daemon-v2 qit-03 --profile research
```

If Incus says the instance already exists, do not launch it again. Enter the
existing instance instead.

Log in as `cdo` with a login shell:

```sh
sudo incus exec qit-03 -- /run/current-system/sw/bin/su - cdo
```

Use `su - cdo`, not `su cdo`; the hyphen sets `HOME` and the login environment
correctly.

## 3. Check out a project

Inside the guest:

```sh
mkdir -p ~/src
git clone https://github.com/cdo256/agda-qit ~/src/agda-qit
cd ~/src/agda-qit
direnv allow
```

The guest has its own Nix daemon and store. Project flakes and `nix develop`
therefore run inside the guest without exposing the host Nix socket:

```sh
nix develop
```

For the Agda pilot:

```sh
just-agda --daemon
```

This starts Emacs inside the guest. Host Emacs socket sharing is not currently
configured.

## 4. Back up a workspace

Back up the complete Incus instance before an image update:

```sh
sudo -E "$(command -v incusdo)" backup qit-03 \
  --output /root/.local/state/incusdo/backups/qit-03-before-update.tar
```

The instance is stopped temporarily for a consistent export and returned to
its previous running state.

## 5. Update the guest software

`update` creates a full backup automatically. It also preserves the mutable
workspace paths `~/src`, `~/.local`, and `~/.config/just-agda`.

Because updating replaces the instance root disk, `--yes` is required:

```sh
sudo -E "$(command -v incusdo)" update \
  nix-dev-research-daemon-v2 qit-03 --yes
```

Choose an explicit backup location when desired:

```sh
sudo -E "$(command -v incusdo)" update \
  nix-dev-research-daemon-v2 qit-03 \
  --backup /root/.local/state/incusdo/backups/qit-03-update.tar \
  --yes
```

## 6. Recover workspace data

If an update completed but restoring the workspace failed, recover the
preserved paths from the full backup:

```sh
sudo -E "$(command -v incusdo)" recover \
  /root/.local/state/incusdo/backups/qit-03-before-update.tar \
  qit-03
```

Recovery streams only the workspace data from the backup. It does not import a
second copy of the guest's large Nix store.

## 7. Restore a complete instance

To create a separate instance containing the complete backed-up guest:

```sh
sudo -E "$(command -v incusdo)" restore \
  /root/.local/state/incusdo/backups/qit-03-before-update.tar \
  qit-03-restored
```

This requires enough storage for another full root disk. Prefer `recover` when
only the project and user state need to be restored.

## Safety notes

- Importing a new image does not change existing instances.
- `update` replaces the root disk; always retain its generated backup.
- Do not use `incus rebuild` manually unless the data has been backed up.
- The guest Nix daemon and Nix store are local to each guest.
- The Incus administration socket and host Nix socket are never exposed to the
  guest.
