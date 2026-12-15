---
name: system-update
description: Update noah's NixOS system by bumping flake inputs in ~/nixos (nixpkgs, home-manager, pi-shop, and the rest), reviewing what changed, verifying, committing, and switching. Use when asked to update, upgrade, or bump the system, packages, or a specific flake input, or to move to a new NixOS release.
---

# Update the system in `~/nixos`

An update is a `flake.lock` change that you review, verify, commit, and switch to. Read `~/nixos/AGENTS.md` first, and use the `nixos-rebuild` skill for the verification and switch details.

## 1. Check the starting state

```sh
cd ~/nixos
git status --short
git log --oneline -5 -- flake.lock
```

If the working tree already has changes, especially to `flake.lock`, stop and ask before you continue. Don't mix an update with unrelated edits, and don't discard someone else's work.

## 2. Bump the inputs

- Every input: `nix flake update`
- Specific inputs: `nix flake update <input> [<input>...]`, such as `nix flake update pi-shop` or `nix flake update nixpkgs home-manager`

Read the input names from `flake.nix`. Bump `nixpkgs` and `home-manager` together, because home-manager's release branch tracks nixpkgs.

Herdr is pinned outside `flake.lock`, so a full update also runs `./scripts/update-herdr`. It rewrites `modules/apps/_herdr-releases.json` to the latest herdr-core and herdr-app releases. Review and commit that file like an input bump, as `herdr: update herdr-core to <v> and herdr-app to <v>`.

An input whose URL in `flake.nix` names a release tag, such as `umu` at `umu-launcher/1.4.4`, never moves either. Compare each tag with `gh release list -R <owner>/<repo> --limit 3`, and to bump one, change the tag in `flake.nix` and run `nix flake update <input>`.

## 3. Review what changed

```sh
git diff flake.lock
```

Summarize each bumped input with its old and new revision. For inputs on GitHub, read the commit range with `gh`, for example `gh api repos/<owner>/<repo>/compare/<old>...<new> --jq '.commits[].commit.message'`. Call out breaking changes, removed options, and anything this repo configures.

Build the new system and compare the closure with the running one:

```sh
nix build .#nixosConfigurations.framework.config.system.build.toplevel -o /tmp/system-update-result
nix store diff-closures /run/current-system /tmp/system-update-result
```

Report notable version bumps: the kernel, mesa, hyprland, and anything with a major-version change.

## 4. Verify

```sh
git add flake.lock
./scripts/verify.sh all
```

If a tier fails, find out which input caused the failure. Fix the module that the change broke, such as a renamed option or a removed package. If no fix is reasonable, revert that one input with `git checkout HEAD -- flake.lock` and bump the others alone, then report the blocker. Never pin an input to an old revision silently.

## 5. Commit

Commit only `flake.lock` and any fixes the update required. Follow the repo's message style:

- One input: `<input>: bump to <short-rev> (<what changed>)`, such as `pi-shop: bump to 4eaede9 (pstack provides set_tasks)`
- Several inputs: `flake: update inputs`, with a body that lists each input's old and new revision and the notable changes

Don't push unless the user asks.

## 6. Switch

Ask before you switch, because the switch changes the running system and needs sudo:

```sh
sudo nixos-rebuild switch --flake ~/nixos#framework
```

If the kernel or firmware changed, tell the user that a reboot applies them.

To roll back, run `sudo nixos-rebuild switch --rollback`, or choose an earlier generation in the boot menu. Then revert the commit with `git revert`.

## Move to a new NixOS release

A release upgrade, such as `nixos-26.05` to `nixos-26.11`, is a separate and larger task than a routine update:

1. In `flake.nix`, change the `nixpkgs` branch and the `home-manager` `release-*` branch together.
2. Run `nix flake update nixpkgs home-manager`.
3. Read the release notes for NixOS and home-manager, and fix the deprecation warnings and removed options that `./scripts/verify.sh` reports.
4. Never change `system.stateVersion` or `home.stateVersion`. They record the state of the original install, not the release that the system runs.

Then continue from step 3 of the routine update.
