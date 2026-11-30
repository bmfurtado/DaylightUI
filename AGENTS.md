# Notes for AI coding tools: the fork's build branch

This file is on `fork-ci`, the default branch of `bmfurtado/DaylightUI`, a personal fork of
`dayightt/DaylightUI`. It describes how the fork is organised and how to work in it. The notes for
DaylightUI's own code are a different file: `AGENTS.md` and `CONTRIBUTING.md` on `main`.

## What must not happen

DaylightUI is source-available, not open source. Its `LICENSE` allows forking to prepare pull
requests and forbids publishing DaylightUI, changed or not, anywhere else. On this fork that means:

- No tags, GitHub releases, packaged zips or uploaded workflow artifacts of DaylightUI. The fork is
  public, so each of those is a public download.
- No upload to CurseForge, Wago or any other host, and no copy of the code in another repository.
- Upstream's `release.yml` must never run here. It is kept off `build` on purpose (see below); do
  not push upstream tags to the fork by hand.

The `build` branch is a merge of branches being prepared as pull requests, for testing them
together. Keep it that.

## Layout

| Thing | What it is |
| --- | --- |
| Remote `origin` | The fork, `bmfurtado/DaylightUI`. |
| Remote `upstream` | The original, `dayightt/DaylightUI`. Read only. Releases are plain `vX.Y.Z` tags made straight from its `main`; there are no release branches. |
| `main` | Upstream's `main`, untouched. Never commit fork-only work to it. |
| `feat/*`, `fix/*` | One branch per change, each meant to become a pull request upstream. Only these two prefixes are picked up. |
| `build` | Newest upstream release tag + every `feat/*` and `fix/*` branch. Written only by the workflow. |
| `fork-ci` | This tooling and nothing else: no DaylightUI code. |

`fork-ci` is the default branch because GitHub runs scheduled workflows only from the default
branch. Keeping the tooling off `main` is what lets branches cut from `main` go upstream clean.

## How the build is made

`.github/workflows/build-branch.yml` runs `.github/scripts/build-branch.sh`:

1. Find the newest upstream tag matching `vX.Y.Z` (or use the `base` input).
2. Hash that tag and the head of every `feat/*` and `fix/*` branch. If the newest `build` commit
   records the same hash (its `Inputs:` line), stop: nothing changed.
3. Otherwise check out the tag and merge each branch in name order. A branch that conflicts is
   left out; a branch upstream already contains is noted and adds nothing.
4. Remove `.github/workflows` from the result and add it to `build` as one snapshot commit whose
   only parent is the previous build. The message lists the base tag, each merged, left-out and
   already-upstream branch with its commit, and the `Inputs:` hash.
5. Open an issue titled `Build branch: merge conflict in <branch>` for each left-out branch, and
   close such issues for branches that no longer conflict.

Snapshot commits (not real merge commits) are deliberate: upstream's workflows never land on
`build`, and the default Actions token can push it (that token may not push commits that touch
workflow files). `build` only ever moves forward, so it is never force-pushed.

It runs:

- once a day at 09:17 UTC,
- when a `feat/*` or `fix/*` branch is deleted,
- when started by hand.

A push to a `feat/*` or `fix/*` branch does **not** start it. GitHub runs a push workflow only if
its file is on the pushed branch, and these branches carry no fork tooling. Nothing can react to a
tag in upstream's repository either. So after a push, or when a new upstream version is out, either
wait for the daily run or start it by hand.

## Day to day

Start a change:

```
git fetch upstream
git switch -c fix/short-name upstream/main
```

Use `feat/` for a feature and `fix/` for a fix. Cut from `upstream/main` (or `main`), never from
`fork-ci` or `build`. Follow `CONTRIBUTING.md` on `main` for the code itself.

Get it into the build:

```
git push -u origin fix/short-name
gh workflow run build-branch.yml --repo bmfurtado/DaylightUI
```

Check what the build holds:

```
git fetch origin
git log -1 origin/build
```

Build on upstream's `main` instead of the newest tag (the next daily run goes back to the tag):

```
gh workflow run build-branch.yml --repo bmfurtado/DaylightUI -f base=main
```

Try the merge locally without pushing anything (from a clone with both remotes):

```
git show origin/fork-ci:.github/scripts/build-branch.sh | bash
```

Take a change out of the build: delete its branch on the fork. Do this once its pull request has
merged upstream.

```
git push origin --delete fix/short-name
```

Send a change upstream: open the pull request from the `feat/*` or `fix/*` branch against
`dayightt/DaylightUI` `main`. Never open one from `build` or `fork-ci`.

## When a branch conflicts

The issue names the branch and the files. Two causes:

- It clashes with the new upstream version: rebase it onto the newest tag or `upstream/main`.
- It clashes with another `feat/*` or `fix/*` branch (they merge in name order, so the later name is
  the one left out): rebase one onto the other, or settle the overlap in one of them. A branch
  rebased onto another can only go upstream after the one beneath it.

Then force-push the branch and start the workflow. The issue closes by itself.

```
git fetch upstream --tags
git rebase <newest tag> fix/short-name
git push --force-with-lease origin fix/short-name
gh workflow run build-branch.yml --repo bmfurtado/DaylightUI
```

## Changing the tooling

- Edit on `fork-ci` and push there. Test the script first with the local dry run above; it pushes
  only when `PUSH=true`.
- Keep `fork-ci` free of DaylightUI's code, and keep the tooling off every other branch.
- Do not shorten the schedule without a reason. The fork is public, so Actions minutes are free,
  but daily was chosen on purpose.
- GitHub turns off scheduled workflows in a repository that has had no activity for 60 days and
  emails the owner first. If the daily run has stopped, re-enable the workflow in the Actions tab.
- Installing the build in the game is done outside this repository, by an addon manager that
  fetches `build` and packages it locally (`.pkgmeta` is in the tree). Nothing here packages it.
