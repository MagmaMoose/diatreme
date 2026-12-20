# Sync the version into your manifests

<!-- sources: action.yml, scripts/inject-version-files.sh -->

`version-file` writes the released version back into the files that carry it (a
`package.json`, a .NET `appsettings.json`, a Helm `Chart.yaml`, an Xcode `.xcconfig`) and
commits them to the release branch. It works with every versioning tool.

## Before you start

- A `mode: release` workflow.
- A token that can push to the release branch. The commit uses the release auth token (the
  Diatreme App, your own App, or `github-token`), so with an App in a ruleset's bypass list it
  can land on a protected branch.

## Steps

Add `version-file` and the path expression for the field:

```yaml
- uses: MagmaMoose/diatreme@v2
  with:
    mode: release
    version-file: |
      package.json
      packages/*/package.json
    version-file-json-path: .version
```

`version-file` takes one path, or several separated by newlines (preferred) or commas, and each
entry may be a glob. `*` and `**` are expanded against the workspace, and everything matched is
committed in one commit, whose message ends with `[skip ci]` so the push doesn't start the
release workflow again.

The format comes from the extension:

| Extension | Tool | Field |
| --- | --- | --- |
| `.yaml`, `.yml` | `yq` | `version-file-yaml-path`, default `.appVersion` (a Helm chart's app version) |
| `.xcconfig` | built in | `MARKETING_VERSION` (the version without a prerelease suffix) and `CURRENT_PROJECT_VERSION` (a build number that always goes up) |
| anything else | `jq` | `version-file-json-path`, default `.Application.Version` |

There's one path expression per format for the whole list, so keep files that share a schema
together.

## One commit, not all or nothing

A file that can't be updated (a missing path, a glob that matched nothing, a path expression the
file's shape rejects) is warned about and left out, and the files that did update are still
committed. So a mistyped entry leaves that one manifest at the old version while the others move.
Nothing fails; the only signal is a `::warning::` in the release log.

None of this can fail the release. It runs once the tag is pushed and before images are
promoted, and every problem it meets, a push the branch protection rejects included, ends as a
warning so the rest of the release carries on. It doesn't run on a `promote-from` run: the
artifact is already built, so a version written then reaches nothing that ships.

## Verify

Read the release log the first time you configure several paths, or open the commit it made.
The `version-files-updated` output, and the **Version files updated** row in the job summary,
count the files written.

## Undo

Remove `version-file`. To roll back a commit it made, revert it like any other commit.

## Next

- [Versioning and environments](../reference/inputs/versioning.md) for the three inputs.
- [Uploading to App Store Connect and TestFlight](upload-to-testflight.md), which pairs a
  release's `.xcconfig` version with an upload.
