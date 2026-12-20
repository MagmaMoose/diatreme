# Caldrith

<!-- sources: .github/workflows/docs.yml, .github/workflows/security.yml,
     .github/workflows/quality.yml, mkdocs.base.yml, .docs-site/wrangler.toml,
     .markdownlint.jsonc, scripts/check-branch-naming.sh -->

Caldrith is the configuration-as-code GitHub App for the organization. It reads
`MagmaMoose/admin` and provisions repository settings and files, workflows included, into every
managed repository. It's how Diatreme reaches the other house tools: the shared release workflow
that calls Diatreme is a file Caldrith provisions. The counterpart page is
[Caldrith: Diatreme](https://docs.magmamoose.com/caldrith/integrations/diatreme/).

## What crosses the boundary

| Direction | What | Contract |
| --- | --- | --- |
| Caldrith to other repositories | The release workflow | `.github/workflows/release.yml`, the template on [Integrations](index.md#the-shared-release-workflow), with Diatreme pinned by SHA. Caldrith's `ManagedFile` model is how "a Diatreme release" is rolled out org-wide. |
| Caldrith to Diatreme | Diatreme's own CI and docs plumbing | `.github/workflows/docs.yml`, `.github/workflows/security.yml`, `.github/workflows/quality.yml`, `mkdocs.base.yml`, `.markdownlint.jsonc` and `.docs-site/wrangler.toml`, each headed "Provisioned by Caldrith from MagmaMoose/admin" or edited by `caldrith[bot]` commits titled `chore: provision required workflows (caldrith)`. |
| Diatreme to Caldrith | Nothing in its own release | Diatreme's repository releases with its own `release.yaml`, which runs `uses: ./` and moves the floating major tag itself, so the shared release workflow isn't provisioned here. |
| Caldrith to Diatreme | Managed pull request branches | `ci/caldrith/managed-files` (or `ci/caldrith/managed-files-<base>`) and `ci/caldrith/automerge-files`. `ci` is one of Diatreme's built-in branch types, so they pass `enforce_branch_naming` in repositories that check it. |
| Diatreme to Caldrith | Version pins it must not undo | When a repository pins a newer Diatreme than the admin template does (a Dependabot bump, for example), Caldrith keeps the newer pin rather than writing the older one back. Where the template pins Diatreme twice (the `ci` step and the `release` step), the higher version counts. |
| Diatreme to Caldrith | Tags that start a chart release | Caldrith's own `chart-release.yml` runs on the `v*` tag Diatreme pushes, so its Helm chart and its image are published from the same commit. |

## Wire them together

You don't wire anything in Diatreme. In `MagmaMoose/admin`, a managed file entry with a
`source` path to the release workflow template provisions it into the repositories you select.
Use `create_only` when repositories customise their release workflow, so Caldrith adds the file
where it's missing and never overwrites it. The schema is in
[Caldrith's configuration reference](https://docs.magmamoose.com/caldrith/configuration/).

To change Diatreme's docs, security or quality workflow, edit the file in `MagmaMoose/admin`,
not here: a local edit is reconciled away on the next run.

## When one side is missing or fails

- **Caldrith down or not installed.** Repositories keep the workflow they have, and Diatreme
  keeps releasing them. Template changes just don't arrive.
- **The template pins a Diatreme input that the pinned version doesn't have.** GitHub warns
  "Unexpected input" and the step ignores it. The current template sets a floor of Diatreme
  v2.16.0 for that reason: the Helm inputs it can render arrived in that release.
- **The org variables for the sinks are unset.** The template passes
  `vars.MM_DEPENDENCYTRACK_URL` and `vars.MM_DEFECTDOJO_URL`. An undefined variable expands to
  an empty string, and Diatreme reads an empty sink URL as "this sink is off", so the release
  succeeds and reports nothing.

## Caldrith is released by Diatreme

Caldrith's repository uses the shared release workflow, so Diatreme versions and tags it, and
its `v*` tag starts Caldrith's chart release.

## Related

- [Contributing](../contributing.md) lists which of Diatreme's files are provisioned.
- [Integrations: Chargate](chargate.md) and [Integrations: Brimyr](brimyr.md) for the two
  provisioned gates.
