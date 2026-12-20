# Using the action

<!-- sources: action.yml, scripts -->

Diatreme is one action with five modes. You pick the mode with `mode`, and most workflows run
`ci` on pull requests and `release` on pushes. This page says what each mode does and points to
the guide for each task. Every input is listed in the [Action reference](reference/action.md).

## Modes

| `mode` | What it does | Typical trigger |
| --- | --- | --- |
| `release` (default) | Works out the version, pushes the tag, publishes the GitHub Release, promotes images, publishes packages and can open a promotion PR. | `push` to the release branch |
| `ci` | Builds and pushes the image: `pr-<N>` on a pull request, `<branch>-<sha7>-<commit time>` on any other event. Can also check branch names and issue references. | `pull_request` |
| `cut-release-branch` | Creates `release/X.Y.Z` for the version in `version-override`. | `workflow_dispatch` |
| `enable-auto-merge` | Turns on GitHub auto-merge for the pull request in `pr-number`. | `pull_request` |
| `app-store-upload` | Uploads a signed `.ipa` or `.pkg` to App Store Connect and can add it to a TestFlight group. | after your own archive step, on macOS |

```yaml
# Build and push the image on a pull request
- uses: MagmaMoose/diatreme@v2
  with:
    mode: ci

# Version, release and promote (the default mode)
- uses: MagmaMoose/diatreme@v2
  with:
    mode: release
    environment: prod

# Turn on auto-merge for a pull request
- uses: MagmaMoose/diatreme@v2
  with:
    mode: enable-auto-merge
    pr-number: ${{ github.event.pull_request.number }}

# Cut release/1.4.0 from the commit the workflow runs on
- uses: MagmaMoose/diatreme@v2
  with:
    mode: cut-release-branch
    version-override: 1.4.0
```

## Versioning-tool detection

`versioning-tool: auto` picks python-semantic-release, semantic-release, GitVersion or
release-please from the files in your repository.
[How versions and environments are decided](versioning.md) has the detection rules and the
deployment models.

## Docker build definition

Diatreme builds with `docker buildx bake` when there's a bake file, falls back to the
`dockerfile` when there isn't, and builds nothing when there's neither. See
[Build images in CI](how-to/build-images-in-ci.md#how-diatreme-decides-what-to-build).

## Building a branch without a pull request

On a push or a dispatch, `mode: ci` tags the image `<branch>-<sha7>-<commit time>`. See
[Build images in CI](how-to/build-images-in-ci.md#build-a-branch-without-a-pull-request).

## Preview environments for pull requests

`image-commit-tag` and `image-building-label` give a GitOps preview controller a tag per commit
and a way to wait for it. See [Run preview environments](how-to/preview-environments.md).

## Image scanning and SBOMs

`image-scan` runs Trivy on the image and, on a release, sends its CycloneDX SBOM to
Dependency-Track and its findings to DefectDojo. See
[Scan and sign images](how-to/scan-and-sign-images.md).

## Signing images and provenance

`image-sign` signs each released image with cosign and attaches SLSA build provenance. See
[Scan and sign images](how-to/scan-and-sign-images.md#sign-released-images).

## Skipping images that are already published

`image-skip-existing` lets a promote that died half way resume. See
[Resume an interrupted promote](how-to/skip-published-images.md).

## Promoting a prerelease to stable

`promote-from` releases a named prerelease, such as `v1.5.0-rc.3`, as its stable version
without rebuilding it. See
[Promoting a release candidate to stable](how-to/promote-a-release-candidate.md).

## Release branches

`mode: cut-release-branch`, `release-branch-versioning`, `release-branch-merge-back` and
`release-branch-cleanup` support a scheduled release train. See
[Releasing from release branches](how-to/release-from-release-branches.md).

## Deploying by pull request

Diatreme releases, and Tremvok's `gitops-pr` target deploys the release by pull request.
`deploy-paths` keeps those deploy pull requests from building images or cutting releases. See
[Integrations: Tremvok](integrations/tremvok.md).

## Branch naming

`mode: ci` checks pull request branch names. See
[Enforce pull request rules](how-to/enforce-pull-request-rules.md#branch-naming).

## Who may cut a release

`allowed-release-actors` limits releases to named people, teams and bots. See
[Restrict who can release](how-to/restrict-who-can-release.md).

## Issue references

`issue-reference` fails a pull request that references no issue. See
[Enforce pull request rules](how-to/enforce-pull-request-rules.md#issue-references).

## Syncing the version into your manifests

`version-file` writes the released version into your manifests and commits them. See
[Sync the version into your manifests](how-to/sync-version-files.md).

## When the broker is down

`auth-mode: public-app` falls back to a second broker hostname on a connection failure or a
5xx. See [The broker](worker.md#when-the-broker-is-down).

## Publishing language packages

`publish-package` publishes to GitHub Packages or a public registry for these values of
`package-ecosystem`: `nuget`, `npm`, `maven`, `gradle`, `rubygems`, `container`, `helm`,
`pip` and `s3`. Every package input is on
[Package publishing and App Store](reference/inputs/packages.md), and two ecosystems have their
own guides: [Publishing a public Helm chart](how-to/publish-a-helm-chart.md) and
[Releasing several packages](how-to/release-several-packages.md).

## Outputs

The action has 25 outputs, listed with their meaning in the
[Action reference](reference/action.md#action-outputs). The ones most workflows read are
`version`, `tag`, `released`, `is-prerelease`, `resolved-environment` and, in `mode: ci`,
`image-tag`.

The three `images-*` counters split a `mode: release` promote: every image is either retagged
from a verified source (`images-promoted`), skipped as already present (`images-skipped`), or
rebuilt (`images-rebuilt`). On a `promote-from` run `images-rebuilt` is always 0.
