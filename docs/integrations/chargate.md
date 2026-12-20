# Chargate

<!-- sources: scripts/scan-image.sh, scripts/upload-sbom-dependency-track.sh,
     scripts/upload-scan-defectdojo.sh, action.yml, .github/workflows/security.yml -->

[Chargate](https://docs.magmamoose.com/chargate/) is the security gate: it fails a pull request
on net-new security findings and uploads the repository's source-dependency SBOM. Diatreme
inventories the assembled image instead. The two tools describe the same repository from two
sides, and they're built to land as separate records on the same servers. The counterpart page
is [Chargate: Diatreme](https://docs.magmamoose.com/chargate/integrations/diatreme/).

## What crosses the boundary

Neither tool calls the other. They meet in Dependency-Track and DefectDojo, and on Diatreme's
own pull requests.

| What | Chargate | Diatreme |
| --- | --- | --- |
| What's scanned | Source code and declared dependencies | The built image: base-image packages plus whatever the Dockerfile added |
| When it reports | Source SBOM on pushes to the default branch; Chargate refuses to upload on pull requests | Released image only, in `mode: release`; the `pr-<N>` scan reports nowhere |
| Dependency-Track project | `dependency_track_project_name`, default `<owner>/<repo>` | `<owner>/<image> (image)` unless `dependency-track-project-name` is set |
| Dependency-Track version | `dependency_track_project_version`, default the ref name | `dependency-track-project-version`, default the release tag |
| Dependency-Track tags | `repo:<name>`, `sbom:source` | `repo:<name>`, `sbom:image` |
| DefectDojo product | `defectdojo_product_name`, default the repository name | `defectdojo-product-name`, no default |
| DefectDojo engagement | `defectdojo_engagement`, default `ci` | `defectdojo-engagement-name`, default `Diatreme image scan` |
| DefectDojo import | reimport | reimport, closing findings no longer present (`defectdojo-close-old: true`) |

So a repository has two Dependency-Track projects, told apart by the `(image)` suffix and the
`sbom:` tag, joined by the shared `repo:<name>` tag. In DefectDojo it has one product with one
engagement per scan type, provided both sides use the same product name.

!!! warning "Don't pin the same Dependency-Track project name in both"
    If you set `dependency-track-project-name` in Diatreme to Chargate's project name, both
    tools upload to one project and each overwrites the other's inventory. Leave Diatreme's
    default.

Chargate also gates Diatreme's own pull requests: `security.yml` runs the Chargate action on
`pull_request` (check `chargate`) and its SBOM-only mode on pushes to `main`.

## Wire them together

Point both at the same servers, and give DefectDojo the same product name:

```yaml
# security.yml: Chargate on pull requests
- uses: MagmaMoose/chargate@v2
  with:
    defectdojo_url: ${{ vars.DEFECTDOJO_URL }}
    defectdojo_token: ${{ secrets.DEFECTDOJO_API_KEY }}
    dependency_track_url: ${{ vars.DEPENDENCYTRACK_URL }}
    dependency_track_api_key: ${{ secrets.DEPENDENCYTRACK_API_KEY }}

# release.yml: Diatreme on the release
- uses: MagmaMoose/diatreme@v2
  with:
    mode: release
    environment: prod
    image-scan: 'true'
    dependency-track-url: ${{ vars.DEPENDENCYTRACK_URL }}
    dependency-track-api-key: ${{ secrets.DEPENDENCYTRACK_API_KEY }}
    defectdojo-url: ${{ vars.DEFECTDOJO_URL }}
    defectdojo-api-key: ${{ secrets.DEFECTDOJO_API_KEY }}
    defectdojo-product-name: ${{ github.event.repository.name }}
```

`${{ github.event.repository.name }}` matches Chargate's default product name.

## When one side is missing or fails

- **Only Chargate.** Dependency-Track shows the repository with its source dependencies, which
  can look like coverage while nothing has inventoried the image that ships.
- **Only Diatreme.** The image is inventoried, and nothing gates pull requests on security.
- **A sink outage.** Both tools treat Dependency-Track and DefectDojo as failure-isolated: an
  outage is a warning, not a red build, unless Diatreme's `image-scan-strict` is on.
- **A newer CycloneDX version than the server accepts.** Diatreme relabels its SBOM down to
  `DT_MAX_CYCLONEDX_SPEC` (default `1.6`), because Dependency-Track rejects a spec version it
  doesn't know with `HTTP 400 Unrecognized specVersion`.

## Chargate is released by Diatreme

Chargate's repository uses the shared release workflow (see
[Integrations](index.md#the-shared-release-workflow)), so Diatreme versions it and scans its
released image.

## Related

- [Scan and sign images](../how-to/scan-and-sign-images.md)
- [Integrations: Ponvara](ponvara.md), which moves both tools' Dependency-Track findings into
  DefectDojo and on to GitHub issues.
