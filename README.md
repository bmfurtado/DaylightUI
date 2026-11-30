# DaylightUI fork tooling

This is a personal fork of [dayightt/DaylightUI](https://github.com/dayightt/DaylightUI), kept to
prepare pull requests back to it. It is not a place to download DaylightUI: get the addon from the
original repository or its CurseForge / Wago pages. DaylightUI is source-available under its own
[license](https://github.com/dayightt/DaylightUI/blob/main/LICENSE).

This branch (`fork-ci`) holds only the fork's own automation, none of DaylightUI's code.

| Branch | What it is |
| --- | --- |
| `main` | Upstream's `main`, untouched. Cut new branches from here (or from `upstream/main`). |
| `feat/*`, `fix/*` | Work in progress, each meant to become a pull request upstream. |
| `build` | The newest upstream release tag with every `feat/*` and `fix/*` branch merged on top, for testing them together in game. Rebuilt by [the workflow](.github/workflows/build-branch.yml). |
| `fork-ci` | This tooling. |

## How the build branch is kept

Every hour, and whenever a `feat/*` or `fix/*` branch is deleted, the workflow takes the newest
upstream `vX.Y.Z` tag, merges each `feat/*` and `fix/*` branch onto it, and adds the result to
`build` as one new snapshot commit (its message lists the base tag and each branch with its
commit). If nothing changed, nothing is pushed. No tag, package or release is made.

A branch that conflicts is left out and gets an issue here; the issue closes on the next clean
build. A branch upstream has already merged adds nothing and can be deleted.

GitHub cannot start the workflow on a push to a `feat/*` or `fix/*` branch, because the workflow
file is not on those branches. A git hook does it from the clone instead: install it once and every
push of such a branch to the fork starts a rebuild.

```
git show origin/fork-ci:.github/scripts/pre-push > .git/hooks/pre-push && chmod +x .git/hooks/pre-push
```

To start a rebuild by hand:

```
gh workflow run build-branch.yml --repo bmfurtado/DaylightUI
```

Add `-f base=main` to build on upstream's `main` instead of the newest tag.

To try the merge locally without pushing anything (from a clone with `origin` and `upstream` set):

```
git show origin/fork-ci:.github/scripts/build-branch.sh | bash
```
