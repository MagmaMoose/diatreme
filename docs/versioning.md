# How versions and environments are decided

<!-- sources: action.yml, scripts/detect-versioning-tool.sh, scripts/force-bump-version.sh,
     scripts/resolve-release-line-version.sh -->

Every `mode: release` run answers two questions before it tags anything: which environment is
this release for, and what's the version? This page explains how Diatreme answers each, so you
can pick the inputs that match how your team ships.

## The environment

`environments` lists your environments in promotion order. The default is
`["dev", "staging", "prod"]`, and the **last entry is always production**: a release to it is a
stable version (`v1.2.3`), and a release to any other environment is a prerelease.

`deployment-model` decides how a run finds its environment:

| `deployment-model` | Name | How the environment is chosen |
| --- | --- | --- |
| `tbd` (default) | Trunk-based development | You pass `environment` on every run. |
| `bbd` | Branch-based development | From the branch, through `branch-map`, for example `{"develop": "dev", "release/*": "staging", "main": "prod"}`. |
| `tbd-pr` | Trunk-based with promotion PRs | From the head branch of the merged `promote/*` pull request. |

With `tbd-pr` and `create-promotion-pr: true`, a prerelease opens the pull request that promotes
it to the next environment, from a branch such as `promote/staging/1.2.3-dev.1` into
`promote-target-branch` (default `main`). There's one open promotion PR per target environment:
a newer prerelease refreshes the existing one instead of opening another. Merging it is the
promotion.

## The prerelease suffix

`prerelease-identifiers` maps each non-production environment to the suffix its versions carry.
The default `{"dev": "dev", "staging": "rc"}` gives `1.3.0-dev.4` in dev and `1.3.0-rc.1` in
staging. Production must not be in the map. A repository with only a production environment
sets it to `{}`.

## The version

`versioning-tool` picks the tool that computes the next version from your history:

| `versioning-tool` | Tool |
| --- | --- |
| `semantic-release-python` | python-semantic-release v10 |
| `semantic-release-npm` | semantic-release v24 |
| `gitversion` | GitVersion, through gittools/actions |
| `release-please` | release-please-action v4 |
| `auto` (default) | detected, see below |

### Detection with `auto`

`auto` looks under `working-directory` in two tiers and fails with an explanation if nothing
matches or the signals conflict. Name a tool explicitly to skip detection.

1. **A tool's own release config wins.** `pyproject.toml` with a `[tool.semantic_release]`
   table, `.releaserc*` or `release.config.*`, `GitVersion.yml` or `GitVersion.yaml`,
   `release-please-config.json` or `.release-please-manifest.json`. Two different tools here is
   a conflict and an error.
2. **Otherwise, ecosystem manifests.** `pyproject.toml`, `setup.py` or `setup.cfg` for
   python-semantic-release; `package.json` for semantic-release; `*.csproj` or `*.sln` for
   GitVersion. When several are present, python beats npm beats GitVersion, so a Python service
   that also carries a `package.json` still resolves to python.

One shared release workflow can therefore serve repositories on different tools.

### Overriding the computed version

- `force-bump: patch`, `minor` or `major` cuts a release when the commits since the last one
  wouldn't, typically from `workflow_dispatch`.
- `version-override: 3.20.0` skips the calculation and uses the version you give. It can't be
  combined with `force-bump`.
- `tag-prefix` (default `v`) is the prefix on the tag. A repository releasing several packages
  gives each its own prefix; see [Releasing several packages](how-to/release-several-packages.md).

### Release branches and promotions

Two flows don't use a versioning tool at all. `release-branch-versioning: branch` takes the
version from a `release/X.Y.Z` branch name, and `promote-from` takes it from the prerelease tag
you name. See [Releasing from release branches](how-to/release-from-release-branches.md) and
[Promoting a release candidate to stable](how-to/promote-a-release-candidate.md).

## Where to look next

- [Versioning and environments](reference/inputs/versioning.md): every input on this page.
- [Release branches and promotion](reference/inputs/release-branches.md): the release-branch
  inputs.
- [Glossary](glossary.md) for TBD, BBD and the other terms.
