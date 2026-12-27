# Makeda AI-running system

**Updated:** 2026-12-26

## 1. Infrastructure and security

- [x] Configure Tailscale.
- [x] Configure deploy-rs.
- [x] Update NixOS and reboot.
- [x] Block all public inbound ports.
  - Linode's provider firewall blocks all incoming ports.
  - NixOS explicitly allows no TCP or UDP ports and does not open SSH or Tailscale's direct UDP port.
  - Verified with Nix evaluation and an active `firewall.service`.
- [x] Restrict tailnet access to authorised devices.
  - Makeda: `makeda` / `100.83.79.10`.
  - SSH is available only over Tailscale; access from Orville was verified.
  - Tailnet ACLs, device approval, and MFA have been configured.
- [x] Create an unprivileged `ai-runner` user without sudo access.
  - System user with group `ai-runner`, home `/var/lib/ai-runner`, no supplementary groups, locked password, and `nologin` shell.
  - No SSH keys or sudo privileges; remote `id ai-runner` was verified.
- [x] Configure SOPS secrets for service credentials.
- [x] Configure automated backups with Restic.
- [x] Configure swap or zram.
- [x] Configure disk, memory and CPU monitoring.
  - Netdata is deployed with the firewall still closed.
  - `netdata.service` is active and its local API at `127.0.0.1:19999` reports Makeda.
- [ ] Tailnet security tightening.
  - [ ] Tailnet-lock.
  - [x] Default-deny connections.
  - [x] Device approval required.
- [ ] Decide whether to make the system configuration repository private or split it into public/private branches.
- [ ] Rotate SSH keys to post-quantum.
- [ ] Configure outbound connection filtering.
- [ ] Configure auditd.
- [ ] Configure remote logging.
- [ ] Configure impermanence on Makeda.

### Infrastructure implementation record

- Firewall hardening: `f247267` (`systems: makeda: Close public inbound ports.`).
- Commit discipline: `e80f9f4` (`root: contributing: Require commits after every change.`).
- AI runner account: `dac469e` and `c748bc3`.
- Netdata: `0504d2c` (`systems: makeda: Enable Netdata monitoring.`).
- Deploy-rs activation and confirmation succeeded for each deployed change.
- Initial AI direction: run orchestration and agents on Makeda using hosted model APIs; local GPU inference is not planned for the first phase.

## 2. Portable Incus research workspaces
> **Current status:** Incus is deployed on Makeda. The `nix-dev` image was imported with the expected fingerprint; its smoke guest booted with the correct tools and received an IPv4 lease.

### Phase 0 — host and policy preparation

- [x] Enable Incus declaratively on Makeda, Orville and Halley.
  - All three import `modules/nixos/incus.nix` as of `4ad4cc2`.
  - Full Makeda NixOS build passed locally with Incus, nftables and preseed.
- [x] Version the image recipe and shared Incus profile, networking and storage configuration.
- [x] Define the `research` directory storage pool and private `incusbr0` bridge; allow guest DNS and DHCP on that bridge.
- [x] Review the host and image changes from Orville:

  ```sh
  git diff 39409d5..HEAD -- modules/nixos/incus.nix systems/{makeda,orville,halley} images packages/default.nix
  nix build .#nixosConfigurations.makeda.config.system.build.toplevel --no-link --no-write-lock-file
  ```

- [x] When ready to deploy, confirm Tailscale SSH works, then apply the reviewed host configuration:

  ```sh
  ssh cdo@makeda hostname
  nix run .#deploy-rs -- .#makeda
  ssh cdo@makeda
  ```

- [x] On Makeda, verify the preseed created the storage pool, bridge and profile. SSH, Incus, preseed and nftables were verified after deployment. The `research` profile has a root disk on pool `research`, a NIC on `incusbr0`, and two-core / 2 GiB limits. The management HTTPS address is unset.

  ```sh
  sudo incus storage show research
  sudo incus network show incusbr0
  sudo incus profile show research
  sudo incus config get core.https_address
  ```

  If a resource is missing, inspect `sudo journalctl -u incus-preseed.service -b` before making manual changes.
- [x] Keep Incus administration private; do not expose the management API publicly.
- [x] After review, activate the shared module on Orville and Halley with their usual local NixOS switch workflow. Run the same pool, bridge and profile checks there.
- [ ] Register Makeda as an authenticated Incus remote over Tailscale.

### Phase 1 — pinned workspace image

- [x] Build the pinned `nix-dev` x86-64 Incus system image from `images/nix-dev.nix`.
  - Build: `nix build .#nix-dev --out-link results/nix-dev --no-write-lock-file`.
  - Outputs: `results/nix-dev/metadata.tar.xz` and `results/nix-dev/rootfs.tar.xz` (338 MiB rootfs).
  - Inspected the archives: x86-64 metadata, `/sbin/init`, Git 2.56.1, Nix 2.35.6 and OpenCode 2.5.1. The image defines the non-root `research` account, flakes, locked passwords and no SSH login. Shared-daemon access is Phase 2.
  - Recipe revision: `a10ec1a`; locked Nixpkgs: `23bf3288d87fd6d46b0f2ef6e7050b770839f5d6`.
  - Computed split-image fingerprint: `0faee7111bff000399736cdd62f5210a4378848d273fa2125352d0d5e90284d7`.
- [x] From Orville, build the archives if needed and transfer them over the existing Tailscale SSH connection:

  ```sh
  nix build .#nix-dev --out-link results/nix-dev --no-write-lock-file
  cat results/nix-dev/metadata.tar.xz results/nix-dev/rootfs.tar.xz | sha256sum
  ssh cdo@makeda 'install -d -m 0700 ~/incus-images/nix-dev'
  scp results/nix-dev/metadata.tar.xz results/nix-dev/rootfs.tar.xz \
    cdo@makeda:incus-images/nix-dev/
  ```

- [x] On Makeda, import the archives. Check that the fingerprint reported by Incus matches the hash from Orville. For a first import, use the `nix-dev` alias; if it already exists, use a new alias or inspect it before replacing it.

  ```sh
  sudo incus image import ~/incus-images/nix-dev/metadata.tar.xz \
    ~/incus-images/nix-dev/rootfs.tar.xz --alias nix-dev
  sudo incus image info nix-dev
  ```

- [x] Launch a disposable smoke-test guest, check the account and base tools, and stop it. Use an unused instance name if `nix-dev-smoke` already exists.

  ```sh
  sudo incus launch nix-dev nix-dev-smoke --profile research
  sudo incus config show nix-dev-smoke --expanded
  sudo incus exec nix-dev-smoke -- su - research -c \
    'id && git --version && nix --version && opencode --version'
  sudo incus exec nix-dev-smoke -- ip -4 addr show dev eth0
  sudo incus exec nix-dev-smoke -- getent ahostsv4 cache.nixos.org
  sudo incus stop nix-dev-smoke
  ```

  Expect `research` to have UID/GID `1000`, an address on the private bridge, and working DNS. This guest checks the base image only; leave project builds and model credentials for Phase 2.
 - [x] Build and boot-test the newer `nix-dev` image on Orville with `cdo` (UID/GID `1000`), Fish, and the selected Home Manager Fish configuration. The generated Fish files are installed without requiring a Nix daemon at boot.
  - Archives: `results/nix-dev-cdo/`. Fingerprint: `28a3f12044e36959d07f0e05a9d4d9c98b0a96f76020be6b66355e1a63e684f2`.
  - The import and smoke test above describe the original image. Use `su - cdo` for the newer image; the existing Orville `qit-01` still uses `su - research`.
- [x] Make the guest environment a `research` variant of `users/cdo` rather than a Fish-only profile. It imports the normal cdo Home Manager modules, uses the development and terminal manifests, installs the complete generated home tree, and exposes the resulting tools in the guest.
  - Image alias on Orville: `nix-dev-research-v2`.
  - Smoke guest: `qit-research-02` (stopped after testing); hostname, writable home state, Fish/Git/OpenCode configuration, `fd`, `rg`, `just-agda`, `lazygit`, and `opencode` were verified.
- [x] Enable a guest-local Nix daemon for project flakes and direnv. The daemon socket and Nix store remain inside each guest; Nix sandboxing is disabled because Incus nesting remains disabled.
  - Image alias on Orville: `nix-dev-research-daemon-v2`.
  - Smoke guest: `qit-research-daemon-02` (stopped after testing); an unprivileged `cdo` user successfully ran `direnv allow` and entered a flake development shell.
- [x] Select Agda and its libraries, plus any Lean, LaTeX or Python tooling, through each project's locked flake.
- [x] Record the image fingerprint and recipe revision separately from the project commit, lockfile and compiler version.
- [x] Keep API keys and credentials out of images and Git. Keep personal GitHub credentials, SSH agents, deployment and backup keys, and host secrets outside guests. Supply only scoped model access at runtime, preferably through a gateway.
- [x] Test image upgrades against the same project commit and retain a rollback point.

### Phase 2 — shared Nix and direct OpenCode pilot

- [x] Define a versioned Incus `research` profile with:
  - [x] `security.privileged: "false"`.
  - [x] `security.nesting: "false"`.
  - [x] `boot.autostart: "false"`.
  - [x] `limits.cpu: "2"`.
  - [x] `limits.memory: "2GiB"`.
  - [x] A root disk supplied by the host storage pool.
  - [x] A private network interface supplied by the host bridge.
- [ ] Initialise `qit-01` from the pinned image and explicit `research` profile.
- [ ] Give guests access to one shared Nix daemon per Incus host as untrusted clients. Prototype an explicitly exposed Unix socket and shared store paths at `/nix/store` via a read-only mount. Prefer a dedicated research store over exposing the host's system store; test which paths guests can read and how new build outputs become visible. Never expose a writable store mount or add guests to `trusted-users`.
- [ ] Verify where builds actually run: a socket to a daemon does not place its build processes inside the submitting guest. Route project builds to a dedicated isolated builder (container or VM), disable local build fallback on the serving daemon, and prove a real uncached sandboxed build succeeds. Try with nesting off first; use a VM if necessary.
- [ ] Manage store capacity, build concurrency and garbage collection globally for the shared daemon. Start with one build job and a store-wide disk budget; keep GC roots for outputs needed by active sessions and bisects. Keep instance disk quotas separate for workspace data.
- [ ] Import a reviewed checkout: use a file snapshot for selected unfinished work, a Git bundle plus reviewed edits for history, or a fresh clone at an approved revision. Verify ownership, exclude secrets and host credential forwarding, and review project hooks and agent settings before running them.
- [ ] Keep each proof task in its own instance, with a private home, full checkout and branch where history is needed, and OpenCode session data on the root disk.
- [ ] As `research`, verify `nix develop --no-write-lock-file -c agda --version`, run a proof check with `nix develop --no-write-lock-file -c agda Proof.agda`, and start OpenCode directly with `nix develop --no-write-lock-file -c opencode`. Pair with `--no-update-lock-file` for checks or bisects that must reject lockfile changes rather than merely avoid saving them.
- [ ] Verify a clean Git bisect can switch between two locked toolchain revisions, reuse store paths, and build a missing version. Record untestable revisions separately from proof failures.
- [ ] Prototype wprs for guest GUI forwarding. Run `wprsd` inside a research guest, forward only its Unix socket through a per-instance Incus proxy, and run `wprsc` on the host so guest Emacs windows use the guest toolchain while appearing on the host desktop. Do not use the raw Emacs server socket as the GUI transport.
  - Keep the wprs socket restricted to the owning user; wprs access includes displayed surfaces and input.
  - Prefer the `wprs` package from nixpkgs if it remains available; otherwise add a pinned package definition.
  - Validate the disposable guest with Emacs before changing the persistent `qit-03` setup.

#### First project: `agda-qit`

- [x] Select `https://github.com/cdo256/agda-qit.git` at `8664747d0d25de06f38f3119333f534913f70b1e` for the pilot. Its default dev shell pins Agda and the standard library and includes Make; `make build` checks `Everything.agda`.
- [x] Launch a local `qit-01` guest on Orville with the `research` profile. Verify DNS and clone the public repository as `research` into `~/project` on branch `pilot/qit-01`, without forwarding credentials.
- [x] Build the locked shell on Orville with Agda 2.8.0 and verify `agda QIT/Category/Initial.agda`.
- [x] Verify the pinned shell in `qit-01` as `research`: `QIT/Category/Initial.agda` type-checks and OpenCode starts with `--version`. The 6.4 GiB shell closure was imported from a temporary read-only binary cache; the mount was removed after import. The guest still has its 2 GiB memory cap.
  - Resume on Orville:

    ```sh
    sudo incus exec qit-01 -- /run/current-system/sw/bin/su - research
    cd ~/project
    nix develop --offline --extra-experimental-features read-only-local-store \
      --store 'local?read-only=true' /nix/var/nix/gcroots/agda-qit-pilot
    ```

  - The full `make build` on Orville fails at this revision because `Everything.agda` imports `QIT.QW.Stage.IteratedMonad`, which is absent from the checkout. Keep that separate from the guest test.
- [ ] Enable live `nix develop` in the guest through the shared Nix setup. A prebuilt shell can test the proof without a daemon socket; changing flake inputs, building missing outputs, and bisecting across toolchain revisions still require the daemon.

### Phase 3 — round-trip pilot

- [ ] Finish or cancel jobs, stop OpenCode cleanly, and record the commit, Git status, lockfile and session ID.
- [ ] Back up unfinished work and list any host mounts or custom volumes.
- [ ] Stop the source and copy the instance to Makeda with a free target name:
  ```sh
  incus stop qit-01
  incus copy qit-01 makeda:qit-01 --mode=push
  incus start makeda:qit-01
  ```
- [ ] Reattach the destination daemon socket and store configuration. Host-mounted Nix paths do not travel with the instance: restore or substitute needed closures on the destination and verify that saved shell references can be recreated.
- [ ] Reissue scoped runtime credentials on the destination and revoke the old ones. Once MCP exists, repoint private DNS and reconnect LibreChat.
- [ ] Verify the OpenCode session, branch, uncommitted edit, untracked files, locked Agda version, and the same proof check in both directions.
- [ ] Keep the old copy offline until the destination and backup are verified.
- [ ] Test the return path by pulling from the laptop into an unused instance name.
- [ ] Use Git branches/bundles plus `opencode session export/import` as the smaller fallback transfer.
- [ ] Keep one active copy of each workspace.

### Phase 4 — optional workspace adapter

- [ ] Implement a guest service that passes explicit tasks and selected files to OpenCode, and exposes only submit, status, diff and cancel. Keep the Incus administration socket outside the guest.
- [ ] Once the adapter is ready, add `qit-01-net` after `research` on each host. Resolve the local host's Tailscale hostname at runtime after Tailscale joins, verify the address belongs to `tailscale0`, and bind `8443` there, forwarding to guest `127.0.0.1:8443`. Fail closed if resolution or interface verification fails. The hard-coded draft proxy was removed in `4c70523`.
- [ ] Allow `8443` only on `tailscale0` and restrict approved sources in both the host firewall and Tailscale policy. Verify denied clients and the public interface cannot reach it.
- [ ] Terminate TLS in the adapter, validate its certificate, and supply a dedicated token at runtime. Test the adapter before enabling LibreChat access.

### Phase 5 — LibreChat on Makeda

- [ ] Before deployment, measure idle Incus/Nix use, peak memory and swap during a cold build, and shared-store disk growth. Measure LibreChat and MongoDB overhead in a test setup and check that Makeda's 4 GiB leaves room for one active job.
- [ ] Deploy LibreChat and MongoDB as persistent services outside research guests. Keep LibreChat private behind Tailscale and HTTPS.
- [ ] Resolve `qit-01.internal` privately to the active host. Configure LibreChat's MCP allowlists and runtime token for that endpoint.
- [ ] Start with one adapter endpoint and keep LibreChat discussion history separate from OpenCode implementation sessions.

### Security hardening — later TODOs

- [ ] Treat the Incus daemon as privileged; never expose its host management socket to guests, OpenCode, or LibreChat.
- [ ] Keep `ai-runner` out of `incus-admin`; use a separate reviewed service for instance management.
- [ ] Use restricted Incus projects and project-scoped client certificates.
- [ ] Use unprivileged guests with non-overlapping UID/GID maps where practical.
- [ ] Keep deployment keys, backup credentials, the full Obsidian vault, and host secrets outside guests.
- [ ] Restrict guest outbound traffic to required destinations, preferably through a model gateway.
- [ ] Block cloud metadata, unrelated tailnet devices, and host services.
- [ ] Enable and test guest-to-guest isolation and bridge/NIC port isolation.
- [ ] Reissue credentials after copying or moving an instance.
- [ ] Back up instances, root disks, and custom volumes independently.
- [ ] Use a VM instead of an Incus container for hostile or untrusted code if required.

### Section 2 decisions still needed

- [ ] Formalisation/research repository URLs and project names.
- [x] Use the pinned NixOS LXC image recipe for `nix-dev`.
- [ ] Shared Nix store location, quota and garbage-collection policy; isolated builder placement.
- [ ] Incus storage pool and workspace disk quota.
- [ ] Private DNS and certificate strategy for the adapter.
- [ ] Whether guests may make arbitrary outbound HTTPS connections or only reach an API gateway and approved Git hosts.
- [ ] How model credentials will be provided without placing provider keys inside guests.

## 3. Agent execution

- [ ] Configure scoped runtime model access for OpenCode.
- [ ] Deploy `AGENTS.md`, specialised agents and skills.
- [ ] Configure sandboxing and filesystem restrictions.
- [ ] Manage Incus lifecycle manually for the pilot; revisit automation once needed.
- [ ] Configure job timeouts, spending limits and concurrency limits.
- [ ] Maintain persistent guest logs, adapter output, OpenCode transcripts, and session IDs.
- [ ] Implement adapter task submission, instance status checking, cancellation, and resume.
- [ ] Require approval before merging changes.

## 4. LibreChat frontend

- [ ] Deploy LibreChat and MongoDB on Makeda as the persistent frontend services.
- [ ] Configure private HTTPS using Tailscale Serve.
- [ ] Disable public registration.
- [ ] Configure reasoning models, STT and TTS.
- [ ] Configure the LibreChat-to-guest adapter integration.
- [ ] Validate that the adapter permits only approved instance-local actions.
- [ ] Create a research supervisor agent capable of delegating and reviewing tasks.

## 5. Verification and automation

- [ ] Automatically type-check completed proofs.
- [ ] Detect new postulates, unsafe compiler flags and altered theorem statements.
- [ ] Produce Git diffs and task summaries.
- [ ] Schedule Obsidian maintenance and research summaries.
- [ ] Notify you when tasks finish or require intervention.

## Review gate

The first Incus deployment on Makeda rolled back to generation 51 after deploy-rs timed out waiting for SSH confirmation. The retry with `eed29f5`, which explicitly permits SSH on `tailscale0`, was confirmed with magic rollback enabled. Image import, guest DHCP/DNS checks, and laptop activation remain pending.
