# Enforce pull request rules

<!-- sources: action.yml, scripts/check-branch-naming.sh, scripts/check-issue-reference.sh -->

`mode: ci` can fail a pull request whose branch name breaks your convention, or that references
no issue. Both checks run on `pull_request` events and need no extra token permissions.

## Before you start

- A workflow that runs `mode: ci` on `pull_request`.

## Branch naming

The check is on by default (`enforce_branch_naming: true`). It accepts
`<type>/<description>` for the built-in types `feat`, `fix`, `chore`, `hotfix`, `docs`,
`refactor`, `perf`, `test`, `ci`, `style`, `build`, `revert`, `deploy`, `release`, `claude` and
`codex`, plus any you add in `extra-branch-prefixes`:

```yaml
- uses: MagmaMoose/diatreme@v2
  with:
    mode: ci
    extra-branch-prefixes: 'spike wip'
```

A team with its own convention replaces the types with whole-name patterns:

```yaml
- uses: MagmaMoose/diatreme@v2
  with:
    mode: ci
    branch-name-patterns: |
      feature/{issue}-{name}
      hotfix/{issue}-{name}
```

`{issue}` is a number, `{version}` is `major.minor.patch`, `{name}` is lowercase words joined by
hyphens, `*` is one path segment and `**` is any depth. Everything else is literal and the whole
name has to match. Bot branches (`dependabot/`, `renovate/`) and Diatreme's own (`promote/`,
`merge-back/`) always pass.

Under `deployment-model: bbd` branches are named after environments, so set
`enforce_branch_naming: false`.

A failing run says why:

```text
Branch 'my-change' does not follow TBD naming convention.
Expected format: <type>/<description>
```

## Issue references

`issue-reference` makes `mode: ci` fail a pull request that doesn't reference an issue, so every
change on the main line traces back to one:

```yaml
on:
  pull_request:
    types: [opened, edited, synchronize, reopened]   # edited: fixing the title re-runs it

jobs:
  ci:
    runs-on: ubuntu-latest
    steps:
      - uses: MagmaMoose/diatreme@v2
        with:
          mode: ci
          issue-reference: title
```

Check the part of the pull request that reaches the main line under the way you merge:

| Value | Checks | For |
| --- | --- | --- |
| `title` | the pull request title | squash merges (the title becomes the commit subject) and merge commits (the title is in the commit body) |
| `commits` | every non-merge commit (subject and body) | rebase merges, where each commit lands as it is |
| `title, commits` | both | when you allow more than one merge method |

A reference is anything GitHub links to an issue: `#4567`, `GH-4567`, `acme/app#4567` or an
issue URL. A `#` right after a letter or digit (`C#12`) isn't one. Bot branches, Diatreme's own
branches and deploy-only pull requests (with `deploy-paths` set) aren't checked. A failing
commit check lists the commits to reword.

## Verify

Open a pull request from a branch called `my-change` with no issue in its title. The ci run
fails with the branch naming error, and with `issue-reference: title` also with
`The pull request title does not reference an issue`.

## Undo

Set `enforce_branch_naming: false`, or remove `issue-reference`.

## Next

- [Pull request rules, release gates and tickets](../reference/inputs/governance.md) for every
  input on this page.
- [Restrict who can release](restrict-who-can-release.md) for the release-side gate.
