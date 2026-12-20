# Brimyr

<!-- sources: .github/workflows/quality.yml, pyproject.toml, broker/pyproject.toml -->

[Brimyr](https://docs.magmamoose.com/brimyr/) is the quality gate: it runs a repository's own
test suite with coverage and fails a pull request whose changed lines aren't covered. Diatreme
releases; Brimyr checks the code before it's released. The two never exchange data. They meet
on pull requests, where both report a check, and in Brimyr's own releases. The counterpart page
is [Brimyr: Diatreme](https://docs.magmamoose.com/brimyr/integrations/diatreme/).

## What crosses the boundary

| Direction | What | Contract |
| --- | --- | --- |
| Brimyr to Diatreme | A check on every Diatreme pull request | Diatreme's `quality.yml` runs the Brimyr action as job `brimyr`, so the check-run context is `brimyr`, next to `chargate` and `diatreme`. It runs with `pr_comment: 'true'` and `token_broker_url: https://broker-brimyr.magmamoose.com`, and leaves `threshold` at Brimyr's default of 80. |
| Diatreme's layout to Brimyr | Test detection | Diatreme is bash and TypeScript at the root, with its only Python under `broker/` in its own `pyproject.toml`; the root `pyproject.toml` holds only release settings. Brimyr doesn't read a nested project's tests as the root's, so on Diatreme it skips cleanly instead of running `pytest` at the root and failing to import the broker. |
| Diatreme to Brimyr | Brimyr's releases | Brimyr's repository uses the shared release workflow, and its versioning is python-semantic-release driven by Diatreme. |

## Wire them together

Run both on pull requests, as separate jobs so each reports its own check:

```yaml
# quality.yml
on:
  pull_request:

permissions:
  contents: read
  id-token: write        # Brimyr's broker, for comments as Brimyr[bot]
  pull-requests: write

jobs:
  brimyr:
    runs-on: ubuntu-latest
    steps:
      - uses: MagmaMoose/brimyr@v1
        with:
          pr_comment: 'true'
```

Add the release workflow from [Integrations](index.md#the-shared-release-workflow) beside it.
Making `brimyr` and `diatreme` required checks in a ruleset holds a merge until the tests pass
and the image builds.

## When one side is missing or fails

- **No Brimyr.** Diatreme releases whatever merges; nothing measures test coverage.
- **Brimyr red.** The pull request can't merge if the check is required, so Diatreme never sees
  the change.
- **A Diatreme pull request with no testable code at the root.** Brimyr passes the check rather
  than failing it.

## Related

- [Integrations: Chargate](chargate.md), the security gate that runs next to Brimyr.
- [Contributing](../contributing.md) for Diatreme's own CI checks.
